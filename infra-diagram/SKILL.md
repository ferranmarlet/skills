---
name: infra-diagram
description: Draw a Mermaid diagram of the project's infrastructure straight from the project's Terraform files (`*.tf`) — extract the real resource dependency graph with `terraform graph` (no cloud credentials, no state), inventory every resource type, collapse IAM/alerting noise, resolve per-environment flags from `*.tfvars`, and write a curated `flowchart` that renders. Use when the user asks to draw, regenerate, audit or slice the infrastructure / deployment diagram (whole platform, or one area such as networking, data, CI/IAM, observability), or when an existing infrastructure diagram has drifted from Terraform.
---

# Skill — Draw the infrastructure diagram from Terraform

Operational skill: start from `*.tf`, end with a `.mmd` that renders and whose every node and edge traces back to a Terraform block. If the project documents its own diagram style or Terraform conventions (for example in `.claude/skills/` or its docs), read them before drawing and follow them. Otherwise use `flowchart LR`, camelCase ids, verb-phrase edge labels and a `%% source:` header.

## Identify terraform folder
Find the folder that contains terraform files. If you are unable to find it or there is more than one, ask for confirmation.

## Identify environments
Find how many environments are being managed with the terraform setup, and how many *.tfvars are there: dev.tfvars, staging.tfvars, production.tfvars and more. If there is more than one, ask for clarification and use a single one to draw the diagram.

## Inputs — settle these first

| Input | Default | Options |
|---|---|---|
| **Scope** | Whole platform | A slice: `edge` (DNS/CDN → load balancer → WAF → backends), `network` (VPC, subnets, NAT, firewall, bastion), `data` (databases, messaging, analytics, encryption keys), `ci-iam` (CI identity, service identities, invoker grants), `observability` (logs, metrics, alerts, dashboards, notification channels) |
| **Output** | Update the project's existing infrastructure diagram. If it has none, write `infrastructure.mmd` at the repo root | A new slice file `infrastructure-<slice>.mmd` next to the main diagram, following the project's naming if it has one, or a diagram shown in chat only |

If the user gave no scope, draw the whole platform into the default output. A slice always goes in its own file, because the main diagram is the overview and stays one diagram.

## Step 1 — Extract the graph and inventory

```bash
~/.claude/skills/infra-diagram/scripts/tf-graph.sh <terraform-dir> "$SCRATCH/infra-graph"
```

The script copies the terraform dir and any local modules it references to the work dir, adds a `backend "local" {}` override, runs `terraform init` + `terraform graph`, and writes:

- `edges.txt` — `a.b -> c.d`, one dependency per line. An edge means "a references c", so it reads as **"a depends on c"**. That is often the reverse of how traffic flows.
- `inventory.txt` — `file:line kind type.name` for every `resource` / `data` block, including those inside modules. Module resources are named `module.<name>.type.name`, as in `edges.txt`.
- `types.txt` — the count of each resource type.

Your real `.terraform` and the remote state are never touched. `terraform init` downloads providers on the first run, which can take a minute. Running `terraform graph` straight inside the terraform dir can fail with "Backend initialization required". That is why the script uses a copy.

The graph shows one node per resource **address**. A `for_each` over a map is one node, not one per key. Expand the instances yourself in Step 2.

## Step 2 — Resolve what the environment actually creates

1. **Topology maps**: find the maps in `locals` or variables that drive `for_each`, such as a map of services. For each key, record the attributes that change the picture, such as whether it is public or internal, its route, whether it has a database, and who may call it.
2. **Merged-in entries**: when a map is built with `merge(...)`, check which entries only join under a flag.
3. **Feature flags**: read every `count = var.x ? 1 : 0` or `for_each = var.x ? ... : {}` (`grep -nE 'count *=|for_each *=' <terraform-dir>/*.tf`). Look up each flag's value in the chosen `*.tfvars`, and use its `default` from the variable declaration when the tfvars file omits it. Also note variables that change what a label should say, such as a high-availability setting.

   Derive these values on every run. Leave out anything the chosen environment does not create.

## Step 3 — Map resource types to diagram nodes

Go through `types.txt` and give every type exactly one fate. **Node** means the type gets its own box. **Fold** means it becomes part of another node's label, or an edge label. **Omit** means it stays out of the diagram, but you still list it in the report (Step 6).

This table uses GCP and Cloudflare types. For other providers, apply the same fate to the equivalent types.

| Terraform types | Fate |
|---|---|
| `google_cloud_run_v2_service` (per topology map key) | Node per service, grouped in edge / internal tier subgraphs |
| `google_cloud_run_v2_job`, `google_cloud_scheduler_job` | Node per job family + one Cloud Scheduler node |
| `google_compute_global_forwarding_rule`, `*_target_http(s)_proxy`, `google_compute_url_map`, `*_backend_service`, `*_region_network_endpoint_group`, `*_ssl_certificate`, `*_ssl_policy`, `*_security_policy`, `*_global_address` | Fold into one or two gateway nodes (HTTPS LB + HTTP redirect listener). Routes go in the label |
| `cloudflare_*`, `tls_*` | One Cloudflare node (DNS + Origin CA) |
| `google_compute_network`, `*_subnetwork`, `google_service_networking_connection`, `*_router`, `*_router_nat`, `*_firewall` | Fold into Cloud NAT / VPC labels in the overview. Separate nodes in the `network` slice |
| `google_compute_instance` + `google_iap_tunnel_instance_iam_member` | Bastion node + operator actor |
| `google_sql_database_instance`, `google_sql_database`, `google_sql_user`, `random_password` | One Cloud SQL node listing the databases |
| `google_pubsub_topic`, `*_subscription`, `*_schema` | One Pub/Sub node in the overview. Per-topic nodes only in the `data` slice |
| `google_bigquery_dataset`, `*_table` | BigQuery node listing datasets |
| `google_kms_*` | Fold into the label of whatever it encrypts (CMEK) |
| `google_secret_manager_secret*` | One Secret Manager node |
| `google_artifact_registry_repository` | Artifact Registry node |
| `google_iam_workload_identity_pool*`, CI `google_service_account` | CI actor node (WIF) |
| `*_iam_member`, `google_project_iam_*`, `google_service_account_iam_member` | **Fold into edge labels.** An invoker grant becomes the "invokes" edge. Never draw IAM bindings as nodes |
| `google_logging_*`, `google_monitoring_*` | One Observability node in the overview. Nodes only in the `observability` slice |
| `google_compute_project_metadata_item`, `google_project_iam_audit_config` | Omit from the overview and list in the report |
| `aws_ecs_service`, `aws_ecs_cluster`, `aws_ecs_task_definition` | Node per service. Cluster and task settings go in its label |
| `aws_autoscaling_group`, `aws_launch_template`, `aws_iam_instance_profile`, `aws_ssm_parameter` (AMI lookup) | Fold into one container instance node, with ASG sizes in the label |
| `aws_ecr_lifecycle_policy` | Fold into the label of the repository node |
| `aws_vpc`, `aws_subnet` | Fold into VPC and subnet tier subgraphs in the overview. Separate nodes in the `network` slice |
| `aws_internet_gateway` | Node, as the egress path (the equivalent of Cloud NAT). `aws_route_table*` folds into its label |
| `aws_caller_identity` | Omit and list in the report |
| `aws_partition`, `aws_availability_zones` | Omit and list in the report |
| `aws_ecs_cluster_capacity_providers` | Fold into the ECS service or task label |
| `aws_ecs_task_definition` without an `aws_ecs_service` (one-off task) | Subgraph for the task, with a node per container when they depend on each other |
| `aws_ecr_repository` | Node |
| `aws_scheduler_schedule`, `aws_scheduler_schedule_group` | One EventBridge Scheduler node with the schedule in its label |
| `aws_s3_bucket` | Node, one for all the buckets that share a `for_each`. `aws_s3_bucket_*` settings fold into its label |
| `aws_db_instance`, `aws_db_subnet_group`, `random_password` | One RDS node |
| `aws_secretsmanager_secret`, `aws_secretsmanager_secret_version` | One Secrets Manager node |
| `aws_cloudwatch_log_group` | One CloudWatch Logs node |
| `aws_vpc_endpoint` | Node on the path to the service it reaches |
| `aws_security_group`, `aws_vpc_security_group_*_rule` | Fold into subnet labels and edges in the overview. Separate nodes in the `network` slice |
| `aws_instance` + `aws_iam_role_policy_attachment` (SSM) | Bastion node + operator actor |
| `aws_iam_role`, `aws_iam_role_policy*`, `aws_iam_policy_document` | Fold into edge labels |

When a type is missing from this table (newly added Terraform), decide its fate, then add a row to the table in this skill.

## Step 4 — Draw the edges

Use `edges.txt` to prove that a relationship exists, then **flip it into a runtime verb**. For example:

- `google_compute_backend_service.x -> google_compute_region_network_endpoint_group.y -> google_cloud_run_v2_service.z` becomes `httpsGateway -->|"routes /<path>/*"| zSvc`.
- `google_cloud_run_service_iam_member.x[…]`, with callers read from the topology map, becomes `callerSvc -->|"invokes (ID token)"| calleeSvc`.
- A secret referenced in a service's `secret_key_ref` becomes `secretManager -->|"mounts … as env into"| …`.
- `cloudflare_dns_record.x -> google_compute_global_address.y` becomes `cloudflare -->|"proxies to the gateway IP"| httpsGateway`.

Some edges do not exist in the dependency graph: who publishes to which topic, and which external provider a service calls. Take those from app config, the env vars on compute resources (`env` blocks, `*_URL` values) and publisher IAM grants. Note in the `%% source:` header which file each kind of edge came from.

## Step 5 — Write the `.mmd`

- First line `%% source: <terraform-dir>/<files used>.tf, ADRs …`, then `flowchart LR`.
- Use one subgraph per cloud project or account, and inside it only the tier subgraphs that carry meaning, such as edge tier, internal tier, jobs and data layer. External actors and SaaS (for example DNS/CDN, third-party APIs, CI and hosted monitoring) go outside it.
- Labels state the Terraform-visible fact the reader needs, such as ingress setting, mTLS requirement or no public IP. Do not paste resource addresses.
- When updating an existing diagram, keep existing node ids and edit only what changed, so the diff stays local.
- For a new slice file, add it to the project's diagram index if it keeps one.

## Step 6 — Verify and report

```bash
~/.claude/skills/infra-diagram/scripts/render.sh <diagram>.mmd "$SCRATCH/<diagram>.svg"
```

`render.sh` runs a pinned `@mermaid-js/mermaid-cli` with `--no-sandbox`. Ubuntu's AppArmor blocks Chromium's user-namespace sandbox, and the input is our own file. A non-zero exit means the diagram does not parse. Open the SVG (Read the file) and look at it.

Then check:

1. **Coverage** — every type in `types.txt` has a fate from Step 3.
2. **Traceability** — every node maps to at least one `inventory.txt` line. Every edge maps to an `edges.txt` line, an IAM grant or a compute resource's env var.
3. **No orphans** — every node has at least one edge.
4. **Env correctness** — every flag-gated part matches the values from Step 2 for the environment drawn.

Report to the user:

- the file written and the path of the rendered SVG
- the environment drawn
- the resource types you omitted, and why
- any drift found between the old diagram and Terraform, for example a service in a topology map that was missing from the diagram, or a node with no Terraform behind it
