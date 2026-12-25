"""Cloud Me — 웹캠 사람 마스크를 Godot로 보내는 프로그램.

웹캠 영상에서 MediaPipe로 사람 영역을 찾아 128x96 마스크(0~255)로 줄인 뒤,
초당 약 20번 UDP로 Godot(기본 127.0.0.1:4242)에 보냅니다.

  python sender.py                 # 기본 웹캠(0번)
  python sender.py --cam 1         # 다른 웹캠
  python sender.py --preview       # 카메라 화면 + 마스크 미리보기 창 띄우기
  python sender.py --mirror        # 좌우 반전 (노트북 셀카 카메라로 시험할 때)
  python sender.py --fake          # 카메라·MediaPipe 없이 가짜 손님으로 시험

패킷: b"CM1" + bytes([128, 96]) + 마스크 12288바이트(행 우선, 위→아래)
"""
import argparse
import math
import os
import socket
import sys
import time
import urllib.request

import numpy as np

MW, MH = 128, 96
MODEL_URL = ("https://storage.googleapis.com/mediapipe-models/image_segmenter/"
             "selfie_segmenter/float16/latest/selfie_segmenter.tflite")
HERE = os.path.dirname(os.path.abspath(__file__))


def header() -> bytes:
    return b"CM1" + bytes([MW, MH])


# ---------- 가짜 손님 (카메라 없이 시험용) ----------
def fake_frames(fps: float):
    import cv2
    t0 = time.time()
    while True:
        t = (time.time() - t0) % 16.0
        img = np.zeros((MH, MW), np.uint8)
        foot = int(MH * 0.84)            # 서는 위치 띠 안
        h = MH * 0.68
        # 0~3초 걸어 들어옴, 3~9초 만세 포즈로 멈춤, 9~12초 걸어 나감, 12~16초 비움
        if t < 3.0:
            cx, pose = -20 + (64 + 20) * (t / 3.0), "walk"
        elif t < 9.0:
            cx, pose = 64.0, "manse"
        elif t < 12.0:
            cx, pose = 64 + (MW + 20 - 64) * ((t - 9.0) / 3.0), "walk"
        else:
            cx, pose = None, None
        if cx is not None:
            _draw_person(cv2, img, cx, foot, h, pose, t)
        # 12~16초: 벽에서 떨어져 지나가는 사람 (발이 화면 아래 밖 → 무시돼야 함)
        if t >= 12.0:
            _draw_person(cv2, img, -20 + (MW + 40) * ((t - 12.0) / 4.0), MH + 6, MH * 1.05, "walk", t)
        yield img
        time.sleep(1.0 / fps)


def _draw_person(cv2, img, cx, foot, h, pose, t):
    def cap(a, b, r):
        cv2.line(img, (int(a[0]), int(a[1])), (int(b[0]), int(b[1])), 255, max(1, int(r * 2)))
        cv2.circle(img, (int(a[0]), int(a[1])), int(r), 255, -1)
        cv2.circle(img, (int(b[0]), int(b[1])), int(r), 255, -1)
    hip = (cx, foot - h * 0.47)
    sh = (cx, foot - h * 0.78)
    head = (cx, foot - h * 0.9)
    sw = math.sin(t * 6.0) * 0.35 if pose == "walk" else 0.0
    cap(hip, sh, h * 0.12)
    cv2.circle(img, (int(head[0]), int(head[1])), int(h * 0.095), 255, -1)
    for s in (-1, 1):
        cap((cx + s * h * 0.06, hip[1]), (cx + s * h * 0.06 + math.sin(sw * s) * h * 0.45, foot - 1), h * 0.06)
        a = 2.65 if pose == "manse" else 0.15 + sw * s
        ax = cx + s * h * 0.15
        cap((ax, sh[1]), (ax + s * math.sin(a) * h * 0.36, sh[1] + math.cos(a) * h * 0.36), h * 0.042)


# ---------- 실제 웹캠 + MediaPipe ----------
def camera_frames(args):
    import cv2
    try:
        import mediapipe as mp
        from mediapipe.tasks import python as mpt
        from mediapipe.tasks.python import vision
    except ImportError:
        sys.exit("mediapipe가 없어요. 'pip install -r requirements.txt' 를 먼저 실행하세요.\n"
                 "(mediapipe는 Python 3.9~3.12를 지원해요. 3.13 이상이면 3.12를 따로 설치하세요.)")
    model = os.path.join(HERE, "selfie_segmenter.tflite")
    if not os.path.exists(model):
        print("모델 내려받는 중:", MODEL_URL)
        urllib.request.urlretrieve(MODEL_URL, model)
    opts = vision.ImageSegmenterOptions(
        base_options=mpt.BaseOptions(model_asset_path=model),
        running_mode=vision.RunningMode.VIDEO,
        output_confidence_masks=True,
        output_category_mask=False)
    seg = vision.ImageSegmenter.create_from_options(opts)

    api = cv2.CAP_DSHOW if os.name == "nt" else cv2.CAP_ANY
    cap = cv2.VideoCapture(args.cam, api)
    cap.set(cv2.CAP_PROP_FRAME_WIDTH, 1280)
    cap.set(cv2.CAP_PROP_FRAME_HEIGHT, 720)
    if not cap.isOpened():
        sys.exit(f"{args.cam}번 웹캠을 열 수 없어요. --cam 1 처럼 다른 번호를 시험해 보세요.")
    t0 = time.time()
    last_ts = -1
    while True:
        ok, frame = cap.read()
        if not ok:
            time.sleep(0.05)
            continue
        h, w = frame.shape[:2]
        # 가운데를 4:3으로 잘라 마스크 비율과 맞춤
        tw = min(w, h * 4 // 3)
        th = tw * 3 // 4
        x = (w - tw) // 2
        y = (h - th) // 2
        frame = frame[y:y + th, x:x + tw]
        if args.mirror:
            frame = cv2.flip(frame, 1)
        rgb = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)
        ts = int((time.time() - t0) * 1000)
        if ts <= last_ts:
            ts = last_ts + 1
        last_ts = ts
        res = seg.segment_for_video(mp.Image(image_format=mp.ImageFormat.SRGB, data=rgb), ts)
        conf = res.confidence_masks[0].numpy_view()
        if conf.ndim == 3:
            conf = conf[..., 0]
        small = cv2.resize(conf, (MW, MH), interpolation=cv2.INTER_AREA)
        mask = np.clip(small * 255.0, 0, 255).astype(np.uint8)
        if args.preview:
            view = frame.copy()
            big = cv2.resize(mask, (view.shape[1], view.shape[0]), interpolation=cv2.INTER_LINEAR)
            view[big > 127] = (view[big > 127] * 0.5 + np.array([255, 200, 120]) * 0.5).astype(np.uint8)
            cv2.imshow("Cloud Me sender (q: quit)", view)
            if cv2.waitKey(1) & 0xFF == ord("q"):
                break
        yield mask
    cap.release()


def main():
    ap = argparse.ArgumentParser(description="웹캠 사람 마스크 → Godot UDP")
    ap.add_argument("--cam", type=int, default=0)
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=4242)
    ap.add_argument("--fps", type=float, default=20.0)
    ap.add_argument("--mirror", action="store_true")
    ap.add_argument("--preview", action="store_true")
    ap.add_argument("--fake", action="store_true", help="카메라 없이 가짜 손님 마스크 보내기")
    args = ap.parse_args()

    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    hd = header()
    src = fake_frames(args.fps) if args.fake else camera_frames(args)
    print(f"보내는 중 → {args.host}:{args.port}  (Ctrl+C로 멈춤)")
    min_dt = 1.0 / args.fps
    last = 0.0
    n = 0
    try:
        for mask in src:
            now = time.time()
            if now - last < min_dt and not args.fake:
                continue
            last = now
            sock.sendto(hd + mask.tobytes(), (args.host, args.port))
            n += 1
            if n % 100 == 0:
                print(f"  {n}프레임 보냄, 사람 영역 {int((mask > 127).mean() * 100)}%")
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
