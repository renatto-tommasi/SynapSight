# 🧠 SynapSight

**SynapSight** is a revolutionary, privacy-first mobile health application designed to bridge the gap between patients and clinicians by actively monitoring medication adherence and seamlessly detecting early signs of cognitive decline.

Built as a secure, end-to-end encrypted platform, SynapSight brings clinical-grade cognitive assessments directly to the patient's smartphone, empowering healthcare providers with actionable, real-time biomarkers without compromising data privacy.

---

## 🌟 Key Features for Buyers & Judges

### 1. 🔒 Uncompromising End-to-End Encryption (E2EE)
In an era of stringent HIPAA and GDPR compliance, patient privacy is non-negotiable. SynapSight implements absolute End-to-End Encryption to ensure that sensitive medical data remains fully confidential:
* **Clinician Key Generation:** Each clinician generates a unique, single-use cryptographic security key for their patients during onboarding.
* **Client-Side Encryption:** A patient’s personally identifiable information (PII), such as Date of Birth and Medical History, as well as their prescribed medications, are heavily encrypted directly on the mobile device *before* being transmitted over the network.
* **Zero-Knowledge Backend:** The SynapSight Azure SQL backend database stores only AES-encrypted ciphertexts. Even database administrators or potential bad actors cannot read patient data. The required decryption keys never leave the patient and clinician devices.

### 2. 👁️ Passive, Gaze-Tracked Cognitive Biomarkers
Detecting neurodegenerative diseases (like Alzheimer's, Parkinson's, or Multiple Sclerosis) requires consistent, high-fidelity monitoring. SynapSight introduces a breakthrough approach to remote screening by utilizing the device's front-facing camera and on-device Machine Learning (MediaPipe Face Mesh).

During routine tests, SynapSight quietly derives powerful clinical metrics in the background—without ever recording or storing the video feed:
* **Blink Rate / Eye Aspect Ratio (EAR):** Measures blink frequency and velocity to detect early hypomimia (reduced facial expressions) common in Parkinson's.
* **Head Posture Tremor & Jitter:** Calculates micro-variances in Pitch, Yaw, and Roll over time to identify subtle resting tremors or involuntary dystonic movements.
* **Saccadic Latency:** Tracks the speed and accuracy of eye responses via a localized 1€-filtered Ridge Regressor to identify cognitive processing delays.

### 3. 🧩 Gamified Symbol-Digit Substitution Task (SDST) 
SynapSight digitizes the gold-standard neuropsychological SDST test directly into the patient's portal. 
* **How it works:** Patients must match symbols to corresponding digits under a 45-second time limit using a randomized spatial matrix.
* **Synergy:** As the patient intensely focuses on the UI, SynapSight's invisible gaze tracker overlays their eye-movements and calculates their cognitive metrics. 
* **Instant Delivery:** Upon finishing the task, the exact accuracy, average response time, and aggregated physical biomarkers (Tremor + EAR) are instantly securely POSTed to the attending clinician for longitudinal review.

### 4. 💊 Comprehensive Medication Adherence
* **Digital Pillbox:** Patients receive an easy-to-digest list of their active prescriptions.
* **Accountability:** Patients log when they take their medication. SynapSight alerts clinicians if a dose is skipped or logged late (e.g., > 2 hours past schedule).

---

## 🛠️ Technical Stack
* **Frontend:** Flutter (Dart) for high-performance iOS and Android cross-platform compilation.
* **Device ML:** Native Android CameraX & Google MediaPipe Tasks Vision for 478-point 3D facial landmarking at 30+ FPS.
* **Backend:** ASP.NET Core 9 Minimal APIs for blazing-fast, scalable REST endpoints.
* **Database:** Entity Framework Core & SQL Server, architected for high-throughput parallel transactions.
* **Security:** AES Base64 cryptography for patient PII and Azure Key Vault integration for backend secrets.

## 🚀 How to Run

### Backend API
```bash
cd backend/SynapSight.API
dotnet restore
dotnet ef database update # Applies the SQL Server Migrations
dotnet run
```

### Mobile App
```bash
cd mobile
flutter pub get
flutter run
```

---
*Empowering patients. Securing data. Advancing clinical care.*
