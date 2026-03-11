# Meeting Notes Application

This is a Flask web/API application for managing meeting notes, deployed on Google Cloud Run with CI/CD using Cloud Build and Cloud Deploy, and exposed via API Gateway.

## Technical Requirements Fulfilled:
- Flask web/API application with three operations:
    - `GET /notes`: Read notes from Firestore.
    - `POST /notes`: Create notes and store in Firestore.
    - `GET /health`: Health check endpoint.
- Application running in Cloud Run.
- Notes saved in Firestore database.
- Cloud Run accessible via API Gateway service in GCP with secure tokens.
- Three environments: `dev` and `prod` for Cloud Run, managed by Cloud Deploy.
- Complete CI/CD pipeline for code build and deploy using Cloud Build, Cloud Deploy, and GitHub.
- Automatic deployment to `dev` upon commit to the repository.
- Promotion to `prod` via Cloud Deploy.
- Version number displayed on the webpage.

## Project Structure

- `src/`: Contains the Flask application code.
    - `main.py`: The main Flask application file.
    - `requirements.txt`: Python dependencies.
    - `templates/index.html`: Frontend HTML for displaying notes and version.
- `cicd/`: Contains CI/CD configuration files.
    - `cloudbuild.yaml`: Cloud Build configuration for building, pushing, and triggering Cloud Deploy.
    - `clouddeploy.yaml`: Cloud Deploy pipeline definition.
    - `skaffold.yaml`: Skaffold configuration for Cloud Deploy.
    - `api_gateway.yaml`: OpenAPI spec for API Gateway.
- `k8s-manifests/`: Kubernetes manifest for Cloud Run services (used by Skaffold).
    - `service.yaml`: Base Cloud Run service definition.
    - `service-dev.yaml`: Patch for dev environment Cloud Run service.
    - `service-prod.yaml`: Patch for prod environment Cloud Run service.
- `scripts/`: Contains utility scripts.
    - `setup_gcp.sh`: Script to set up all necessary GCP resources.
- `Dockerfile`: Dockerfile for containerizing the Flask application.

## Deployment Steps

Follow these steps to deploy the application to your Google Cloud Project.

### Prerequisites

1.  **Google Cloud Project:** Ensure you have an active Google Cloud Project.
2.  **gcloud CLI:** Install and initialize the `gcloud` command-line tool.
3.  **GitHub Repository:** Your code should be pushed to a GitHub repository.

### 1. Initial GCP Setup

Run the `setup_gcp.sh` script to enable necessary services, create service accounts, set up Firestore, Cloud Deploy pipelines, and API Gateway.

```bash
chmod +x scripts/setup_gcp.sh
./scripts/setup_gcp.sh
```

**Note:** The `setup_gcp.sh` script will automatically replace `PROJECT_ID` placeholders in the CI/CD configuration files with your current `gcloud` configured project ID.

### 2. Set up Cloud Build Trigger

After running the setup script, you need to configure a Cloud Build trigger in your GCP project:

1.  Go to **Cloud Build -> Triggers** in the Google Cloud Console.
2.  Click **"Create trigger"**.
3.  **Name:** `notes-app-ci-cd` (or similar).
4.  **Region:** `global` (or the region where your repository is located).
5.  **Event:** `Push to a branch`.
6.  **Source:**
    *   **Repository:** Select your GitHub repository.
    *   **Branch:** `^main$` (or your main development branch).
7.  **Configuration:**
    *   **Type:** `Cloud Build configuration file`.
    *   **Location:** `cicd/cloudbuild.yaml`.
8.  Click **"Create"**.

### 3. Deploying to Dev Environment

Once the Cloud Build trigger is set up, every push to your `main` branch will automatically:
1.  Build the Docker image of your application.
2.  Push the image to Google Container Registry (GCR).
3.  Create a new release in Cloud Deploy.
4.  Deploy the release to the `dev` Cloud Run environment.

You can monitor the progress in **Cloud Build -> History** and **Cloud Deploy -> Delivery Pipelines**.

### 4. Promoting to Prod Environment

To promote a successfully deployed `dev` release to `prod`, you will use the `gcloud` CLI:

1.  **Get the release name:** Find the release name from the Cloud Deploy console or using `gcloud deploy releases list --delivery-pipeline notes-app-pipeline --region us-central1`. The release name will typically be in the format `release-<SHORT_SHA>`.
2.  **Promote the release:**
    ```bash
    gcloud deploy releases promote 
        --delivery-pipeline=notes-app-pipeline 
        --release=<YOUR_RELEASE_NAME> 
        --to-target=prod 
        --region=us-central1
    ```
    Replace `<YOUR_RELEASE_NAME>` with the actual release name.

### 5. Accessing the Application

#### Web Interface (Cloud Run)

The `dev` and `prod` environments will have their own Cloud Run URLs. You can find these URLs in the Cloud Run console under the respective service names (`notes-app-dev` and `notes-app-prod`).

#### API Gateway

The API Gateway provides a single, secure endpoint for your API.
You can get the API Gateway URL using the following command:

```bash
gcloud api-gateway gateways describe notes-api-gateway --location=us-central1 --project=$(gcloud config get-value project)
```

**Note:** The API Gateway configuration currently points to the `dev` Cloud Run service URL. To point to `prod`, you would need to update `cicd/api_gateway.yaml` with the `prod` Cloud Run service URL and redeploy the API Gateway configuration. In a more advanced setup, you could have separate API Gateways or dynamic routing.

## Local Development

To run the application locally:

1.  **Clone the repository:**
    ```bash
    git clone <your-repo-url>
    cd <your-repo-directory>
    ```
2.  **Install dependencies:**
    ```bash
    pip install -r src/requirements.txt
    ```
3.  **Set up Firestore Emulator (Optional):**
    For local development without connecting to a live Firestore, you can use the Firestore emulator.
    *   Install the Firebase CLI: `npm install -g firebase-tools`
    *   Start the emulator: `firebase emulators:start --only firestore`
    *   Set the `FIRESTORE_EMULATOR_HOST` environment variable:
        ```bash
        export FIRESTORE_EMULATOR_HOST="localhost:8080" # (or the port the emulator runs on)
        ```
        (You would also need to modify `main.py` to use `firestore.Client()` without arguments for emulator connection.)
4.  **Run the application:**
    ```bash
    python src/main.py
    ```
    The application will be accessible at `http://localhost:8080`.

## Important Security Note

In `scripts/setup_gcp.sh`, for simplicity, the Cloud Build service account is granted the `roles/owner` role. **In a production environment, it is highly recommended to follow the principle of least privilege** and grant only the specific roles and permissions required for the service account to perform its tasks (e.g., `roles/run.admin`, `roles/clouddeploy.admin`, `roles/container.developer`, `roles/iam.serviceAccountUser` for specific service accounts, etc.).
