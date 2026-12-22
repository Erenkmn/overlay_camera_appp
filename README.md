# Pose! 📸

**Pose!** is an open-source camera application built with Flutter that helps you recreate any pose or composition from a reference photo. Pick an image from your gallery, overlay it semi-transparently on your live camera feed, line up your shot — and capture it.

> 🤖 *Built for Android as an open-source practice project, exploring modern app development workflows with the assistance of AI coding agents.*

---

## ✨ Features

### Reference Overlay
- **Gallery Reference:** Select any photo from your device as a live shooting guide.
- **Opacity Slider:** Tune the transparency of the reference to see both your subject and the guide clearly.
- **Pinch & Drag:** Resize the reference with a pinch gesture and move it freely around the frame.
- **Fit to Camera:** Snap the reference back to the camera frame with a smooth animation (also available from the menu).
- **Mirror Mode:** Flip the reference horizontally.
- **Change Reference Anytime:** Pick a new photo or reuse your last shot as the new reference.

### 🤖 AI Pose Alignment (BETA)
- **Double-Tap Alignment:** Double-tap the screen and on-device ML Kit pose detection analyzes the live camera frame and your reference photo. The reference overlay is scaled and positioned so the body pose in the reference matches yours.
- Works fully **on-device** using Google's ML Kit pose detection.

### Camera
- **Front / Rear Switching**
- **Flash Modes:** Off / Auto / Always (rear camera)
- **Zoom Slider:** Camera zoom up to the device's maximum
- **Timer:** 3 / 5 / 10 second countdown, tap again to cancel
- **Aspect Modes:** Full screen / 3:4 / Square
- **Grid Lines:** Optional rule-of-thirds guides

### Gallery & Sharing
- **Auto-Save:** Captured photos are saved directly to your gallery in a dedicated *Pose!* album.
- **In-App Gallery:** Browse your shots without leaving the app, open any photo full screen and zoom in.
- **Share:** Send your photos to any app via the system share sheet.

### Experience
- **Bilingual UI:** Automatically Turkish or English based on device language.
- **Neon Dark Theme:** Clean dark design with an animated neon intro.

---

## 📱 Screenshots

<p align="center">
  <img src="https://github.com/user-attachments/assets/27caf267-a829-4937-b51c-428d91864e11" width="300" alt="Screenshot 1" />
  &nbsp;&nbsp;
  <img src="https://github.com/user-attachments/assets/b4b9e4f7-2655-45fd-b7f0-b0f5b08f764a" width="300" alt="Screenshot 2" />
</p>

---

## 📥 Download

Grab the latest APK from the [Releases](https://github.com/Erenkmn/overlay_camera_appp/releases/latest) page and install it on your Android device.

> Android will ask you to allow installation from unknown sources. Accept it, and grant camera and gallery permissions when the app asks.

---

## 🚀 Getting Started

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) installed
- Android Studio / VS Code with Flutter & Dart plugins
- An Android device or emulator (a physical device is recommended for camera features)

### Installation

1. **Clone the repository:**
   ```bash
   git clone https://github.com/Erenkmn/overlay_camera_appp.git
   cd overlay_camera_appp
   ```

2. **Install dependencies:**
   ```bash
   flutter pub get
   ```

3. **Run the app:**
   ```bash
   flutter run
   ```

---

## 🛠️ Tech Stack

- **Framework:** [Flutter](https://flutter.dev/) & Dart
- **Target Platform:** Android
- **Key Packages:**
  - [`camera`](https://pub.dev/packages/camera) — live preview and capture
  - [`google_mlkit_pose_detection`](https://pub.dev/packages/google_mlkit_pose_detection) — on-device pose alignment
  - [`photo_manager`](https://pub.dev/packages/photo_manager) — in-app gallery
  - [`share_plus`](https://pub.dev/packages/share_plus) — system share sheet
  - [`gal`](https://pub.dev/packages/gal) — saving photos to the gallery
  - [`image_picker`](https://pub.dev/packages/image_picker) — reference photo selection
  - [`permission_handler`](https://pub.dev/packages/permission_handler) — runtime permissions
- **Development Workflow:** Developed iteratively with the help of AI agents to explore AI-assisted software engineering, UI prototyping, and debugging.

---

## 🗺️ Roadmap

- [x] Pick reference image from gallery
- [x] Semi-transparent overlay with opacity slider
- [x] Pinch-to-zoom and drag gestures for the reference
- [x] Front/rear camera switching and flash modes
- [x] Timer, grid lines and aspect ratio modes
- [x] Save captures to gallery, in-app gallery and sharing
- [x] AI pose alignment with double-tap (BETA)
- [ ] Outline / edge-detection mode for clearer pose guides
- [ ] Reference pose library with ready-made templates

---

## 🤝 Contributing

Contributions, issues, and feature requests are welcome! Since this is a learning and practice project, feel free to fork the repo, experiment with new features, and submit a Pull Request.

1. Fork the Project
2. Create your Feature Branch (`git checkout -b feature/AmazingFeature`)
3. Commit your Changes (`git commit -m 'Add some AmazingFeature'`)
4. Push to the Branch (`git push origin feature/AmazingFeature`)
5. Open a Pull Request

---

## 📄 License

This project is open-source and available under the [MIT License](LICENSE).
