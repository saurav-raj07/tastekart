# TasteKart

TasteKart is a food-delivery web application. Customers can browse restaurants, manage a cart, save delivery addresses, place orders, and simulate UPI payment. Partners can manage restaurants, menus, and order status. An admin view lists partner restaurants.

The frontend is built with vanilla HTML, CSS, and JavaScript. The backend is built with FastAPI and MongoDB, with an API gateway serving the frontend and forwarding browser requests to the internal services.

## Features

- Customer registration and login
- Restaurant and menu browsing
- Single-restaurant cart and checkout flow
- Simulated UPI payment confirmation
- Customer order history
- Saved delivery addresses with optional Mappls autocomplete
- Partner registration and login
- Restaurant onboarding and open/closed status
- Partner menu availability management
- Partner order workflow: placed → preparing → ready → delivered
- Admin restaurant overview

## Architecture

```text
Browser
   │
   ▼
app / API gateway (:3001)
   ├── user-service    (:3002)  auth, profiles, addresses, sessions
   ├── order-service   (:3003)  orders, payments, order status
   ├── partner-service (:3004)  partner accounts, restaurants, menus
   └── catalog-service (:3005)  restaurant catalog and checkout preview
                                  │
                                  ▼
                              MongoDB (:27017)
```

All browser API calls use the `/api/...` gateway contract. Internal services require the shared `SERVICE_TOKEN` header. For this local demo, the services use the same MongoDB database and shared JWT configuration.

## Requirements

- Docker Desktop with Docker Compose
- Git
- Optional: a Mappls access token for address autocomplete
- AWS CLI and Terraform for AWS infrastructure deployment

## Run with Docker

From the repository root:

```bash
docker compose up --build -d
```

Then open:

- Customer app: <http://localhost:3001>
- Customer login: <http://localhost:3001/login>
- Customer profile: <http://localhost:3001/profile>
- Customer orders: <http://localhost:3001/orders>
- Partner workspace: <http://localhost:3001/partner>
- Admin workspace: <http://localhost:3001/admin>
- Health status: <http://localhost:3001/api/health>

To stop the stack without deleting data:

```bash
docker compose stop
```

To stop and remove containers while keeping the MongoDB volume:

```bash
docker compose down
```

Do not use `docker compose down -v` unless you intentionally want to delete the local MongoDB data.

## Environment configuration

Docker Compose supplies development defaults. For local configuration, create an ignored `.env` file in the repository root:

```dotenv
MAPPLS_ACCESS_TOKEN=
JWT_SECRET=replace-with-a-long-random-secret
SERVICE_TOKEN=replace-with-a-long-random-service-token
TASTEKART_ADMIN_EMAIL=admin@tastekart.local
TASTEKART_ADMIN_PASSWORD=change-this-password
```

`MAPPLS_ACCESS_TOKEN` is optional. Without it, the profile page still supports manual address entry.

The default credentials and tokens in `docker-compose.yml` are for local development only. Replace them before exposing the application outside a trusted local environment.

## Data persistence

MongoDB stores its files in the named Docker volume `tastekart_mongo_data`, mounted at `/data/db`. Stopping or recreating the application containers does not remove this volume.

The data is deleted only when the volume is explicitly removed, for example:

```bash
docker compose down -v
```

For a backup, use `mongodump` against the MongoDB container. The AWS deployment uses a separate private MongoDB EC2 host; its connection string is an output of the Terraform stack.

## AWS infrastructure

I use Terraform in [`deploy/terraform`](deploy/terraform) to provision the AWS infrastructure that runs TasteKart: VPC networking, EKS 1.36, managed nodes, ECR repositories, an encrypted S3 state bucket, an Amazon Linux Jenkins EC2 instance (`m7i-flex.large` by default), and an Amazon Linux private MongoDB EC2 instance (`c7i-flex.large` by default).

Kubernetes manifests for the five TasteKart services are in [`deploy/kubernetes`](deploy/kubernetes). They deploy the application to EKS and expose the API gateway through an AWS LoadBalancer. MongoDB remains on the private EC2 host; create the Kubernetes Secret from the Terraform output before applying the manifests.

Run the local application with Docker Compose when developing. Use Terraform when preparing the AWS environment. The configured environment is `prod` in `ap-southeast-2`:

```bash
cd deploy/terraform
terraform init
terraform plan -var-file=terraform.tfvars
terraform apply -var-file=terraform.tfvars
```

I keep the detailed AWS setup instructions in [`deploy/terraform/README.md`](deploy/terraform/README.md). The Terraform configuration creates billable AWS resources and stores the Terraform state in S3.

## Automated Jenkins provisioning

Jenkins is provisioned automatically by Terraform and EC2 user-data. No package installation or Jenkins setup wizard interaction is required after SSH access is available.

Terraform creates the Jenkins EC2 instance, IAM instance profile, and an AWS Secrets Manager secret for the generated administrator password. The user-data template at [`deploy/terraform/user_data/jenkins.sh.tftpl`](deploy/terraform/user_data/jenkins.sh.tftpl) then:

- Installs Java 21, Terraform, Docker, Git, AWS CLI, kubectl, and Helm on Amazon Linux 2023.
- Installs Jenkins using the RPM repository and current Jenkins signing key.
- Adds both `ec2-user` and `jenkins` to the Docker group.
- Reads the generated Jenkins administrator password from Secrets Manager.
- Installs the plugin list from [`deploy/terraform/jenkins/plugins.txt`](deploy/terraform/jenkins/plugins.txt), including Pipeline, Git/GitHub, AWS credentials, ECR, Docker, Kubernetes, credentials, testing, and workspace plugins.
- Creates the Jenkins administrator and security configuration with Jenkins Configuration as Code (JCasC).
- Disables the initial Jenkins setup wizard and starts Jenkins automatically.
- Grants the Jenkins IAM role access to the EKS cluster through an EKS access entry and `AmazonEKSClusterAdminPolicy`.

Retrieve the generated login details from Terraform:

```bash
terraform output -raw jenkins_admin_username
terraform output -raw jenkins_admin_password
terraform output -raw jenkins_url
```

The repository includes [`deploy/jenkins/Jenkinsfile`](deploy/jenkins/Jenkinsfile) and a standalone [`tastekart-deployment-end-to-end-pipeline.sh`](deploy/jenkins/tastekart-deployment-end-to-end-pipeline.sh) script. Run the script with Jenkins administrator credentials to create or update one regular Pipeline job through the Jenkins REST API; no Multibranch job, seed job, or Jenkins user-data change is required. The current pipeline checks out the repository, runs application validation, builds the five Docker images, and pushes them to ECR. Kubernetes deployment stages can be added to this same file next.

### Create the Jenkins Pipeline job

From the repository root, run the standalone script:

```bash
chmod +x deploy/jenkins/tastekart-deployment-end-to-end-pipeline.sh
./deploy/jenkins/tastekart-deployment-end-to-end-pipeline.sh
```

The script automatically reads the Jenkins URL, administrator username, and generated administrator password from the Terraform state under `deploy/terraform`. It then creates or updates the regular `tastekart-deployment-pipeline` job through the Jenkins REST API. The job checks out the configured Git branch, reads `deploy/jenkins/Jenkinsfile`, and polls for new commits every five minutes.

If Terraform state is not available locally, provide Jenkins credentials explicitly:

```bash
export JENKINS_URL="http://<JENKINS_PUBLIC_IP>:8080"
export JENKINS_USER="sauravadmin"
export JENKINS_API_TOKEN="<YOUR_JENKINS_API_TOKEN>"
./deploy/jenkins/tastekart-deployment-end-to-end-pipeline.sh
```

The pipeline job was created successfully through the REST API. The Jenkins Stage View evidence is available here:

![TasteKart Jenkins pipeline Stage View](evidence/jenkins/Pipeline-created-in-jenkins.png)

The screenshot records the initial pipeline run. The job and checkout stages were created successfully; the later build, ECR, Kubernetes, and health-check stages shown in the screenshot require the remaining deployment implementation and configuration.

## API overview

The gateway exposes these main route groups:

| Route | Purpose |
| --- | --- |
| `/api/auth/*` | Customer authentication, profile, addresses, logout |
| `/api/admin/auth/login` | Admin login |
| `/api/restaurants` | Public restaurant catalog |
| `/api/checkout/preview` | Checkout total preview |
| `/api/orders` | Create and list customer orders |
| `/api/payments/{order_id}` | Simulated payment confirmation |
| `/api/partner/auth/*` | Partner registration and login |
| `/api/partner/profile` | Partner profile management |
| `/api/partner/restaurants` | Partner restaurant and menu management |
| `/api/partner/orders/{order_id}/status` | Partner order status updates |
| `/api/admin/restaurants` | Admin restaurant overview |

The internal services are not intended to be called directly from the browser.

## Repository layout

```text
backend/
├── app/                         # API gateway and static frontend host
├── database/                    # MongoDB client and collection handles
├── services/
│   ├── catalog_service/         # Public catalog and checkout preview
│   ├── order_service/           # Orders and payments
│   ├── partner_service/         # Partner workspace APIs
│   └── user_service/            # Customer/admin identity APIs
└── shared/                      # Auth, models, password helpers, DB startup

frontend/
├── pages/customer/              # Customer pages
├── pages/partner/               # Partner dashboard
├── pages/admin/                 # Admin dashboard
├── scripts/                     # Page behavior and API calls
├── styles/                      # Page stylesheets
└── assets/                      # Images and branding
```

## Development checks

Compile the Python backend:

```bash
python3 -m compileall -q backend
```

Check JavaScript syntax:

```bash
for file in $(rg --files frontend/scripts -g '*.js'); do
  node --check "$file" || exit 1
done
```

Check whitespace and patch formatting:

```bash
git diff --check
```

## Notes

- This is a local demo, not a production payment system. The UPI flow marks an order as paid without contacting a payment provider.
- The default CORS policy is permissive for local development.
- Authentication tokens are stored in browser `localStorage` for simplicity.
- There is currently no automated test suite; use the health endpoint and manually exercise customer, partner, and admin flows after changes. Automated tests remain a planned production-readiness deliverable.
- The root `.env` and macOS `.DS_Store` files are ignored local artifacts and are not part of the application build.

## License

See [LICENSE](LICENSE).
