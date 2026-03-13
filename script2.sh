#!/bin/bash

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

sleep 5

SERVICE_ACCOUNT_EMAIL="${SERVICE_ACCOUNT_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"


DEV_SERVICE_URL=$(gcloud run services describe ${CLOUD_RUN_SERVICE_NAME_DEV} --region=${REGION} --project=${PROJECT_ID} --format="value(status.url)")
PROD_SERVICE_URL=$(gcloud run services describe ${CLOUD_RUN_SERVICE_NAME_PROD} --region=${REGION} --project=${PROJECT_ID} --format="value(status.url)")

echo "Dev Service URL: ${DEV_SERVICE_URL}"
echo "Prod Service URL: ${PROD_SERVICE_URL}"

# Update API Gateway config with Cloud Run URLs
# For simplicity, we'll use the DEV_SERVICE_URL for now. In a real scenario, you might want to switch between dev/prod API Gateways
sed -i "s|CLOUD_RUN_SERVICE_URL|${DEV_SERVICE_URL}|g"  api_gateway.yaml

# Create an API
echo "Creating API: ${API_ID}"
gcloud api-gateway apis create ${API_ID} --project=${PROJECT_ID}

sleep 10

# Create an API Config
echo "Creating API Config from api_gateway.yaml..."
API_CONFIG_ID="${API_ID}-config-$(date +%Y%m%d%H%M%S)"
gcloud api-gateway api-configs create ${API_CONFIG_ID} \
    --api=${API_ID} \
    --openapi-spec=api_gateway.yaml \
    --project=${PROJECT_ID} \
    --backend-auth-service-account=${SERVICE_ACCOUNT_EMAIL} \
    --display-name="Notes App API Config"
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