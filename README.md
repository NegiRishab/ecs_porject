# DevSync on Amazon ECS Fargate

A hands-on AWS learning project that deploys the existing DevSync containers on Amazon ECS with AWS Fargate.

## Architecture

- Internet-facing Application Load Balancer in public subnets.
- Frontend, backend and chat run as ECS Fargate services in private subnets.
- Migration is a one-time ECS task, not a continuously running service.
- MongoDB and Redis remain on the separate database EC2 instance.
- PostgreSQL remains on Amazon RDS.
- Fargate tasks have no public IP; the NAT Gateway provides outbound access.
- ECS Service Connect will provide private backend/chat service communication.

## Existing application images

- `ankit42098/devsync-main` — backend, TCP 5000
- `ankit42098/devsync-chat` — chat/WebSocket, TCP 4000
- `ankit42098/devsync-frontend` — Nginx frontend, TCP 8080
- `ankit42098/devsync-backend-migrate` — one-time TypeORM migration

No application code or image changes are planned.

## Environment variables

Put the application values in the local `terraform.tfvars` file under `terraform/networking`, using the `app_environment` map shown in `terraform.tfvars.example`. The real `terraform.tfvars` file is ignored by Git.

Terraform places the required variables directly into the ECS task definitions. It generates `FRONTEND_URL` and `PUBLIC_FRONTEND_URL` from the Terraform-managed ALB DNS name. It also builds the Redis and MongoDB connection URLs from the database host and credentials.

**Important:** Terraform state and ECS task definitions will contain these values in plaintext. This is the deliberately simple learning setup requested for now; restrict access to state and AWS task definitions. We can move to a secret manager later.

## Current build status

- [x] Terraform networking foundation created and applied
- [x] ECS cluster and task execution role defined
- [x] CloudWatch log groups and Service Connect namespace defined
- [x] Backend, chat, frontend and migration task definitions defined
- [x] Runtime environment variables configured directly in task definitions
- [ ] Provide the RDS CA bundle inside backend and migration containers
- [ ] Confirm frontend Nginx proxy routes and application health-check paths
- [ ] Add ALB target groups/listener rules and Fargate ECS services
- [ ] Configure Service Connect aliases for backend/chat communication
- [ ] Add database EC2 and RDS ingress rules from the ECS task security group
- [ ] Run migration task and validate the complete application

## Region and cost

The practice region is `ap-southeast-2` (Sydney). NAT Gateway, ALB, Fargate tasks, CloudWatch logs and other AWS resources can incur charges.
