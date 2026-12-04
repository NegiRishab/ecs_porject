# DevSync on Amazon ECS Fargate

A hands-on AWS learning project that runs the existing DevSync application and its supporting databases on Amazon ECS with AWS Fargate.

## Learning architecture

- Internet-facing Application Load Balancer in public subnets.
- Frontend, backend, chat, PostgreSQL, MongoDB and Redis run as ECS Fargate services in private subnets.
- Migration is a separate one-time ECS task.
- Fargate tasks have no public IP; the NAT Gateway provides outbound access to pull container images and reach AWS APIs.
- ECS Service Connect provides private service-to-service aliases for the frontend, backend and chat workloads (for example, `backend` and `chat`).
- A private Cloud Map DNS namespace registers PostgreSQL, MongoDB and Redis so application services and the standalone migration task can resolve the database containers.
- CloudWatch receives container logs.

## Important learning-only storage warning

PostgreSQL, MongoDB and Redis run inside Fargate tasks for this exercise. No EBS or EFS volume is attached. Their data is stored in the task's temporary storage and can be lost when a task is replaced or redeployed. Redis is deliberately configured without persistence. Frontend, backend and chat use Service Connect; the database services use private Cloud Map DNS to keep their task sizes smaller. The app task sizes include headroom for the Service Connect proxy sidecar.

This is a disposable learning environment, not a production database architecture. Do not put important data into these containers.

## Existing application images

- `ankit42098/devsync-main` — backend, TCP 5000
- `ankit42098/devsync-chat` — chat/WebSocket, TCP 4000
- `ankit42098/devsync-frontend` — Nginx frontend, TCP 8080
- `ankit42098/devsync-backend-migrate` — one-time TypeORM migration

Database images:
- `postgres:16-alpine`
- `mongo:7`
- `redis:7-alpine`

No application code or existing application image changes are planned.

## Environment variables

Copy `terraform.tfvars.example` to `terraform.tfvars` under `terraform/networking` and replace the example credentials. The real `terraform.tfvars` file is ignored by Git.

Terraform generates the PostgreSQL, MongoDB and Redis connection URLs from the supplied credentials and private Cloud Map DNS names. It also generates the public frontend URL from the ALB DNS name.

Terraform state and ECS task definitions contain the supplied values in plaintext. This is the deliberately simple learning setup requested for now; restrict access to Terraform state and ECS task definitions. Move credentials to a secret manager before any production use.

## Deployment order

1. Keep `enable_application_services = false` in `terraform.tfvars`, then review and apply the Terraform plan. This creates the cluster, database services, app task definitions, Service Connect, Cloud Map and ALB, but leaves backend, chat and frontend at desired count 0.
2. Wait until PostgreSQL, MongoDB and Redis are running and healthy.
3. Run the migration task once. It uses the private Cloud Map DNS name `postgres.devsync-ecs-practice.internal`.
4. After the migration exits with code 0, change `enable_application_services = true` in `terraform.tfvars` and run `terraform apply` again. This starts backend, chat and frontend.
5. Check all six ECS services in the console and open the `frontend_url` Terraform output to test the application.

Example migration command (run from the AWS CLI after Terraform has been applied; substitute the output values):

```bash
aws ecs run-task \
  --region ap-southeast-2 \
  --cluster <ecs_cluster_name> \
  --task-definition <migration_task_definition_arn> \
  --launch-type FARGATE \
  --network-configuration "awsvpcConfiguration={subnets=[<private_subnet_id_1>,<private_subnet_id_2>],securityGroups=[<ecs_tasks_security_group_id>],assignPublicIp=DISABLED}"
```

Wait for the task to stop and inspect its exit code and CloudWatch log stream. A successful migration container exit code is `0`.

## Current build status

- [x] Existing VPC, public/private subnets, IGW, NAT Gateway and ALB foundation retained
- [x] ECS cluster and task execution role
- [x] Task definitions for frontend, backend, chat, PostgreSQL, MongoDB, Redis and migration
- [x] Fargate service definitions for all six long-running workloads (application services are gated until migration)
- [x] Service Connect aliases for internal service communication
- [x] Private Cloud Map DNS registration for database services
- [x] ALB listener and frontend IP target group
- [x] CloudWatch log groups for all workloads
- [ ] Review Terraform plan locally
- [ ] Apply Terraform with application services disabled; verify the three database services
- [ ] Run the migration task and verify exit code 0
- [ ] Enable application services, apply again and validate the complete application

## Region and cost

The practice region is `ap-southeast-2` (Sydney). NAT Gateway, ALB, Fargate tasks, CloudWatch logs and other AWS resources can incur charges. Stop or scale down the services when not practicing.
