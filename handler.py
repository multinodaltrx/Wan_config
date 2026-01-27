import runpod
import requests
import os
import uuid
import json
import time
import subprocess
import shutil
import boto3
import traceback
import sys
from websocket import create_connection

# --- CONFIGURATION ---
COMFY_PORT = 8188
COMFY_HOST = "127.0.0.1"
SERVER_ADDRESS = f"{COMFY_HOST}:{COMFY_PORT}"
NETWORK_VOLUME = "/runpod-volume"

# --- CLOUDFLARE R2 / AWS S3 CONFIG ---
S3_BUCKET = os.environ.get("S3_BUCKET_NAME")
S3_ACCESS_KEY = os.environ.get("S3_ACCESS_KEY_ID")
S3_SECRET_KEY = os.environ.get("S3_SECRET_ACCESS_KEY")
S3_ENDPOINT_URL = os.environ.get("S3_ENDPOINT_URL")
S3_PUBLIC_DOMAIN = os.environ.get("S3_PUBLIC_DOMAIN")

def log(message, level="INFO"):
    print(f"[{level}] {message}", flush=True)

# --- HELPER: UPLOAD LOCAL FILE TO COMFYUI API ---
def upload_file_to_comfy(local_path, content_type="image"):
    """
    Uploads a file from /tmp to ComfyUI's internal storage via API.
    Returns the filename that ComfyUI expects in the JSON.
    """
    try:
        with open(local_path, 'rb') as f:
            files = {'image': f} 
            response = requests.post(f"http://{SERVER_ADDRESS}/upload/image", files=files)
            response.raise_for_status()
            return response.json()["name"]
    except Exception as e:
        log(f"Failed to upload {local_path} to ComfyUI: {e}", "ERROR")
        raise e

# --- HELPER: UPLOAD RESULT TO CLOUD ---
def upload_to_cloud(filepath):
    log(f"☁️ Uploading {filepath} to Cloud Storage...")
    try:
        s3 = boto3.client('s3',
            endpoint_url=S3_ENDPOINT_URL,
            aws_access_key_id=S3_ACCESS_KEY,
            aws_secret_access_key=S3_SECRET_KEY
        )
        filename = os.path.basename(filepath)
        s3.upload_file(filepath, S3_BUCKET, filename)
        return f"{S3_PUBLIC_DOMAIN}/{filename}"
    except Exception as e:
        log(f"❌ Upload Failed: {e}", "ERROR")
        traceback.print_exc()
        return None

# --- HELPER: DOWNLOAD INPUTS ---
def download_file(url, extension):
    try:
        log(f"⬇️ Downloading: {url}")
        response = requests.get(url)
        response.raise_for_status()
        filename = f"{uuid.uuid4()}{extension}"
        filepath = os.path.join("/tmp", filename)
        with open(filepath, "wb") as f:
            f.write(response.content)
        return filepath
    except Exception as e:
        log(f"Error downloading {url}: {e}", "ERROR")
        raise e

# --- MAIN HANDLER ---
def handler(job):
    temp_files = [] 
    
    try:
        job_input = job["input"]
        log(f"🚀 Starting Job: {job['id']}")
        
        # 1. DOWNLOAD INPUTS
        # Defaulting to .mp3 since your workflow uses mp3
        image_path = download_file(job_input["image_url"], ".png")
        audio_path = download_file(job_input["audio_url"], ".mp3") 
        temp_files.extend([image_path, audio_path])

        # 2. UPLOAD TO COMFYUI INTERNAL STORAGE
        comfy_image_name = upload_file_to_comfy(image_path)
        comfy_audio_name = upload_file_to_comfy(audio_path)
        log(f"✅ Assets uploaded to ComfyUI: {comfy_image_name}, {comfy_audio_name}")

        # 3. LOAD WORKFLOW
        if not os.path.exists("lipsync.json"):
            return {"error": "lipsync.json not found in container!"}

        with open("lipsync.json", "r") as f:
            workflow = json.load(f)
        
        # 4. INJECT VARIABLES (FIXED NODE IDs)
        
        # Node 12: Load Image
        workflow["12"]["inputs"]["image"] = comfy_image_name
        
        # Node 19: Load Audio
        workflow["19"]["inputs"]["audio"] = comfy_audio_name
        
        # Node 17: Positive Prompt (WanVideoTextEncodeCached uses 'positive_prompt')
        if "prompt" in job_input:
            workflow["17"]["inputs"]["positive_prompt"] = job_input["prompt"]
            
        # Node 14: Image Scale (Resolution)
        if "width" in job_input and "height" in job_input:
            workflow["14"]["inputs"]["width"] = int(job_input["width"])
            workflow["14"]["inputs"]["height"] = int(job_input["height"])

        # 5. SUBMIT JOB
        client_id = str(uuid.uuid4())
        p = {"prompt": workflow, "client_id": client_id}
        
        try:
            requests.post(f"http://{SERVER_ADDRESS}/prompt", json=p)
        except Exception as e:
            return {"error": f"ComfyUI API refused connection: {e}"}

        # 6. WAIT FOR COMPLETION (WebSocket Method)
        log("⏳ Waiting for WebSocket execution...")
        ws = create_connection(f"ws://{SERVER_ADDRESS}/ws?clientId={client_id}")
        output_filename = None
        
        # Timeout: 25 minutes (1500s)
        start_time = time.time()
        while time.time() - start_time < 1500:
            out = ws.recv()
            if isinstance(out, str):
                message = json.loads(out)
                if message['type'] == 'executing':
                    data = message['data']
                    if data['node'] is None and data['prompt_id'] == job['id']:
                        break # Finished
                if message['type'] == 'executed':
                    data = message['data']
                    if 'output' in data:
                        output_data = data['output']
                        if 'videos' in output_data:
                            output_filename = output_data['videos'][0]['filename']
                            break 
        ws.close()

        if not output_filename:
            return {"error": "Timeout or WebSocket failed to report output."}

        # 7. LOCATE RESULT
        local_result_path = f"/opt/ComfyUI/output/{output_filename}"
        if not os.path.exists(local_result_path):
             return {"error": f"File detected but not found on disk: {local_result_path}"}

        log(f"✅ Video Generated: {local_result_path}")

        # 8. BACKUP TO VOLUME (Optional)
        try:
            os.makedirs(NETWORK_VOLUME, exist_ok=True)
            backup_path = os.path.join(NETWORK_VOLUME, output_filename)
            shutil.copy2(local_result_path, backup_path)
        except Exception as e:
            log(f"Backup failed (Non-fatal): {e}", "WARN")

        # 9. UPLOAD TO CLOUD (Public Link)
        public_url = upload_to_cloud(local_result_path)
        
        # 10. CLEANUP
        for f in temp_files:
            if os.path.exists(f):
                os.remove(f)

        if public_url:
            return {"video_url": public_url, "status": "success"}
        else:
            return {"error": "Failed to upload video to S3/R2."}

    except Exception as e:
        log(f"🔥 CRITICAL CRASH: {e}", "FATAL")
        traceback.print_exc()
        return {"error": f"Server Error: {str(e)}", "details": traceback.format_exc()}

# --- STARTUP ---
log("System Starting...")
subprocess.Popen(["python3", "main.py", "--listen", "127.0.0.1", "--port", "8188", "--disable-auto-launch"])

# Health Check Loop
retries = 0
while retries < 30:
    try:
        requests.get(f"http://{SERVER_ADDRESS}/system_stats")
        log("ComfyUI is Online!")
        break
    except:
        time.sleep(1)
        retries += 1

if retries >= 30:
    log("ComfyUI Failed to Start!", "FATAL")
    sys.exit(1)

log("Starting RunPod Serverless Listener...")
runpod.serverless.start({"handler": handler})