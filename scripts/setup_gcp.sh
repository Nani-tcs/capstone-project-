#!/bin/bash

check_status() {
    if [ $? -ne 0 ]; then
        echo "Command failed in iteration $1. Exiting."
        exit 1 # Or 'return 1' depending on your scope
    fi
}

 

# Exit immediately if a command exits with a non-zero status.
set -e

# --- Configuration ---
PROJECT_ID=$(gcloud config get-value project)
REGION="us-central1"
CLOUD_RUN_SERVICE_NAME_DEV="notes-app-dev"
CLOUD_RUN_SERVICE_NAME_PROD="notes-app-prod"
CLOUD_DEPLOY_PIPELINE_NAME="notes-app-pipeline"
API_GATEWAY_NAME="notes-api-gateway"
API_ID="notes-api"
SERVICE_ACCOUNT_NAME="notes-app-cloudbuild"
FIRESTORE_DATABASE_ID="(default)" # Use '(default)' for the default database
check_status
sleep 5


# --- 1. Enable necessary GCP services ---
echo "Enabling GCP services..."
gcloud services enable \
    artifactregistry.googleapis.com \
    cloudbuild.googleapis.com \
    run.googleapis.com \
    clouddeploy.googleapis.com \
    apigateway.googleapis.com \
    servicemanagement.googleapis.com \
    servicecontrol.googleapis.com \
    firestore.googleapis.com \
    cloudresourcemanager.googleapis.com \
    --project=${PROJECT_ID}
check_status
sleep 10

# --- 2. Create a service account for Cloud Build ---
echo "Creating service account ${SERVICE_ACCOUNT_NAME}..."
gcloud iam service-accounts create ${SERVICE_ACCOUNT_NAME} \
    --display-name="Service account for Notes App Cloud Build" \
    --project=${PROJECT_ID}
check_status
sleep 10

SERVICE_ACCOUNT_EMAIL="${SERVICE_ACCOUNT_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"

# --- 3. Grant necessary roles to the service account ---
echo "Granting roles to ${SERVICE_ACCOUNT_EMAIL}..."
gcloud projects add-iam-policy-binding ${PROJECT_ID} \
    --member="serviceAccount:${SERVICE_ACCOUNT_EMAIL}" \
    --role="roles/owner" # For simplicity, granting owner. In production, use more granular roles.
check_status
sleep 10

# --- 4. Set up Firestore (if not already set up) ---
echo "Setting up Firestore in Native mode..."
# Check if Firestore is already set up in Native mode
# This command will fail if Firestore is not in Native mode, or not initialized
# We will just try to create and ignore if it already exists
gcloud firestore databases create --location=${REGION} --database=${FIRESTORE_DATABASE_ID} || true
echo "Firestore setup complete."
check_status
sleep 10

# --- 5. Create Cloud Deploy delivery pipeline and targets ---
echo "Creating Cloud Deploy pipeline and targets..."

# Replace PROJECT_ID placeholders in CI/CD configurations
sed -i "s/trainocat-1773203472185/${PROJECT_ID}/g" cicd/skaffold.yaml
sed -i "s/trainocat-1773203472185/${PROJECT_ID}/g" k8s-manifests/service.yaml
sed -i "s/trainocat-1773203472185/${PROJECT_ID}/g" k8s-manifests/service-dev.yaml
sed -i "s/trainocat-1773203472185/${PROJECT_ID}/g" k8s-manifests/service-prod.yaml
sed -i "s/trainocat-1773203472185/${PROJECT_ID}/g" cicd/clouddeploy.yaml
check_status
sleep 5

gcloud deploy apply --file=cicd/clouddeploy.yaml --region=${REGION} --project=${PROJECT_ID}
check_status
sleep 10

# --- 6. Set up API Gateway ---
echo "Setting up API Gateway..."

# Deploy initial Cloud Run services to get their URLs for API Gateway config
echo "Deploying dummy Cloud Run services to get URLs for API Gateway..."
gcloud run deploy ${CLOUD_RUN_SERVICE_NAME_DEV} \
    --image="gcr.io/cloudrun/hello" \
    --region=${REGION} \
    --allow-unauthenticated \
    --project=${PROJECT_ID} 

check_status
sleep 10

gcloud run deploy ${CLOUD_RUN_SERVICE_NAME_PROD} \
    --image="gcr.io/cloudrun/hello" \
    --region=${REGION} \
    --allow-unauthenticated \
    --project=${PROJECT_ID} 
check_status
sleep 10

DEV_SERVICE_URL=$(gcloud run services describe ${CLOUD_RUN_SERVICE_NAME_DEV} --region=${REGION} --project=${PROJECT_ID} --format="value(status.url)")
PROD_SERVICE_URL=$(gcloud run services describe ${CLOUD_RUN_SERVICE_NAME_PROD} --region=${REGION} --project=${PROJECT_ID} --format="value(status.url)")

echo "Dev Service URL: ${DEV_SERVICE_URL}"
echo "Prod Service URL: ${PROD_SERVICE_URL}"

# Update API Gateway config with Cloud Run URLs
# For simplicity, we'll use the DEV_SERVICE_URL for now. In a real scenario, you might want to switch between dev/prod API Gateways
sed -i "s|CLOUD_RUN_SERVICE_URL|${DEV_SERVICE_URL}|g" cicd/api_gateway.yaml

# Create an API 
echo "Creating API: ${API_ID}"
gcloud api-gateway apis create ${API_ID} --project=${PROJECT_ID}
check_status
sleep 10

# Create an API Config
echo "Creating API Config from cicd/api_gateway.yaml..."
API_CONFIG_ID="${API_ID}-config-$(date +%Y%m%d%H%M%S)"
gcloud api-gateway api-configs create ${API_CONFIG_ID} \
    --api=${API_ID} \
    --openapi-spec=cicd/api_gateway.yaml \
    --project=${PROJECT_ID} \
    --backend-auth-service-account=${SERVICE_ACCOUNT_EMAIL} \
    --display-name="Notes App API Config"
check_status
sleep 10

# Deploy the API Gateway
echo "Deploying API Gateway: ${API_GATEWAY_NAME}..."
gcloud api-gateway gateways create ${API_GATEWAY_NAME} \
    --api=${API_ID} \
    --api-config=${API_CONFIG_ID} \
    --location=${REGION} \
    --project=${PROJECT_ID} \
    --display-name="Notes App API Gateway"

echo "API Gateway setup complete. Gateway URL will be available shortly."
check_status
sleep 10

echo "GCP setup script finished successfully!"
echo "Next steps:"
echo "1. Commit your code to your GitHub repository."
echo "2. Set up a Cloud Build trigger for your GitHub repository (if not already done)."
echo "   - Trigger type: Push to a branch (e.g., main)"
echo "   - Cloud Build configuration file: /cicd/cloudbuild.yaml"
echo "3. The first commit will deploy to the 'dev' environment via Cloud Build and Cloud Deploy."
echo "4. To promote to 'prod', use: gcloud deploy releases promote --delivery-pipeline=${CLOUD_DEPLOY_PIPELINE_NAME} --release=<release-name> --to-target=prod --region=${REGION}"
echo "5. The API Gateway URL can be found using: gcloud api-gateway gateways describe ${API_GATEWAY_NAME} --location=${REGION} --project=${PROJECT_ID}"
#HHHHHHHH000000 ..