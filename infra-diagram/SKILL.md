---
name: infra-diagram
description: Draw a Mermaid diagram of the project's infrastructure straight from the Terraform files in the project, *.tf` — extract the real resource dependency graph with `terraform graph` (no GCP credentials, no state), inventory every resource type, collapse IAM/alerting noise, resolve per-environment flags from `*.tfvars`, and write a curated `flowchart` that renders. Use when the user asks to draw, regenerate, audit or slice the infrastructure / deployment diagram (whole platform, or one area such as networking, data, CI/IAM, observability), or when `05-deployment.mmd` has drifted from Terraform.
---

# Skill — Draw the infrastructure diagram from Terraform

Operational skill: start from `*.tf`, end with a `.mmd` that renders and whose every node and edge traces back to a Terraform block. Syntax and house style come from the repo's `architecture-diagrams` skill (`.claude/skills/architecture-diagrams/SKILL.md`) (`flowchart LR`, camelCase ids, verb-phrase edge labels, a `%% source:` header). Terraform layout and the `local.services` map come from the repo's `terraform-conventions` skill (`.claude/skills/terraform-conventions/SKILL.md`). Read both before drawing.

## Identify terraform folder
Find the folder that contains terraform files. If you are unable to find it or there is more than one, ask for confirmation.

## Identify environments
Find how many environments are being managed with the terraform setup, and how many *.tfvars are there: dev.tfvars, staging.tfvars, production.tfvars and more. If there is more than one, ask for clarification and use a single one to draw the diagram.

## Inputs — settle these first

| Input | Default | Options |
|---|---|---|
| **Scope** | Whole platform | A slice: `edge` (Cloudflare → LB → Cloud Armor → NEGs), `network` (VPC, subnet, PSA, NAT, firewall, bastion), `data` (Cloud SQL, Pub/Sub, BigQuery, KMS), `ci-iam` (WIF, CI SAs, per-service SAs, invoker grants), `observability` (log buckets/sinks, metrics, alerts, dashboards, channels) |
| **Environment** | Both, with env-only parts marked | `staging` or `production` only |
| **Output** | Update `.architecture/05-deployment.mmd` | A new slice file `.architecture/NN-infra-<slice>.mmd` (next free number), or a diagram shown in chat only |

If the user gave no scope, draw the whole platform into `05-deployment.mmd`. A slice always goes in its own file, because 05 is the overview and stays one diagram.

## Step 1 — Extract the graph and inventory

```bash
~/.claude/skills/infra-diagram/scripts/tf-graph.sh "$SCRATCH/infra-graph"
```

The script copies `infra/` to the work dir, adds a `backend "local" {}` override, runs `terraform init` + `terraform graph`, and writes:

- `edges.txt` — `a.b -> c.d`, one dependency per line (~220 today). An edge means "a references c", so it reads as **"a depends on c"**. That is often the reverse of how traffic flows.
- `inventory.txt` — `file:line kind type.name` for every `resource` / `data` block (~190 today).
- `types.txt` — the count of each resource type (~65 types today).

Your real `infra/.terraform` and the GCS state are never touched. `terraform init` downloads providers on the first run, which takes about a minute. Running `terraform graph` straight inside `infra/` fails with "Backend initialization required". That is why the script uses a copy.

The graph shows one node per resource **address**. A `for_each` over `local.services` is one node, not one per service. Expand the instances yourself in Step 2.

## Step 2 — Resolve what each environment actually creates

1. **`infra/locals.tf` → `local.services`** is the service topology (ADR 0008). For each key record `exposed` (edge vs internal tier), `public_path` (gateway route), `stateful` (it gets a database, user, `smp-<key>-database-url` secret and migrate job) and `invokers` (who holds `run.invoker` on it). Every per-service Cloud Run service, NEG, backend, URL-map path and IAM grant comes from this map.
2. **Merged-in services**: `local.services` is a `merge(...)`. Check which entries only join under a flag (for example the SolidGate pair in `solidgate.tf`, gated by `solidgate_enabled`).
3. **Feature flags**: read every `count = var.x ? 1 : 0` or `for_each = var.x ? ... : {}` (`grep -nE 'count *=|for_each *=' infra/*.tf`). Look up each flag's value in `*.tfvars`, and use its `default` in `variables.tf` when a tfvars file omits it. Flags that change the picture today:

   | Flag | staging | production |
   |---|---|---|
   | `solidgate_enabled` | `true` | unset → default `false` |
   | `gateway_iap_enabled` | `true` | `false` |
   | `expose_dunning` | `true` | `true` |
   | `db_availability_type` | `ZONAL` | `REGIONAL` |

   Re-derive this table every run, never copy it, because the flags move. When drawing both environments, draw env-only parts with a dashed edge (`-.->`) and a label such as `"…only where solidgate_enabled (staging)"`. That matches the existing `expose_dunning` edge in 05.

## Step 3 — Map resource types to diagram nodes

Go through `types.txt` and give every type exactly one fate. **Node** means the type gets its own box. **Fold** means it becomes part of another node's label, or an edge label. **Omit** means it stays out of the diagram, but you still list it in the report (Step 6).

| Terraform types | Fate |
|---|---|
| `google_cloud_run_v2_service` (per `local.services` key) | Node per service, grouped in edge / internal tier subgraphs |
| `google_cloud_run_v2_job`, `google_cloud_scheduler_job` | Node per job family + one Cloud Scheduler node |
| `google_compute_global_forwarding_rule`, `*_target_http(s)_proxy`, `google_compute_url_map`, `*_backend_service`, `*_region_network_endpoint_group`, `*_ssl_certificate`, `*_ssl_policy`, `*_security_policy`, `*_global_address` | Fold into one or two gateway nodes (HTTPS LB + HTTP redirect listener). Routes go in the label |
| `cloudflare_*`, `tls_*` | One Cloudflare node (DNS + Origin CA) |
| `google_compute_network`, `*_subnetwork`, `google_service_networking_connection`, `*_router`, `*_router_nat`, `*_firewall` | Fold into Cloud NAT / VPC labels in the overview. Separate nodes in the `network` slice |
| `google_compute_instance` + `google_iap_tunnel_instance_iam_member` | Bastion node + operator actor |
| `google_sql_database_instance`, `google_sql_database`, `google_sql_user`, `random_password` | One Cloud SQL node listing the databases |
| `google_pubsub_topic`, `*_subscription`, `*_schema` | One Pub/Sub node in the overview. Per-topic nodes only in the `data` slice (or use `08-topology.mmd`) |
| `google_bigquery_dataset`, `*_table` | BigQuery node listing datasets |
| `google_kms_*` | Fold into the label of whatever it encrypts (CMEK) |
| `google_secret_manager_secret*` | One Secret Manager node |
| `google_artifact_registry_repository` | Artifact Registry node |
| `google_iam_workload_identity_pool*`, CI `google_service_account` | GitHub Actions (WIF) actor node |
| `*_iam_member`, `google_project_iam_*`, `google_service_account_iam_member` | **Fold into edge labels.** An invoker grant becomes the "invokes" edge. Never draw IAM bindings as nodes |
| `google_logging_*`, `google_monitoring_*` | One Observability node in the overview. Nodes only in the `observability` slice |
| `google_compute_project_metadata_item`, `google_project_iam_audit_config` | Omit from the overview and list in the report |

When a type is missing from this table (newly added Terraform), decide its fate, then add a row to the table in this skill.

## Step 4 — Draw the edges

Use `edges.txt` to prove that a relationship exists, then **flip it into a runtime verb**:

- `google_compute_backend_service.x -> google_compute_region_network_endpoint_group.y -> google_cloud_run_v2_service.z` becomes `httpsGateway -->|"routes /<public_path>/*"| zSvc`.
- `google_cloud_run_service_iam_member.invoker[…]`, read from the `invokers` lists, becomes `callerSvc -->|"invokes over the VPC mesh (ID token)"| calleeSvc`.
- A secret referenced in a service's `secret_key_ref` becomes `secretManager -->|"mounts … as env into"| …`.
- `cloudflare_dns_record.gateway -> google_compute_global_address.gateway` becomes `cloudflare -->|"proxies to the gateway IP"| httpsGateway`.

Some edges do not exist in the dependency graph: who publishes to which topic, and which external PSP a proxy calls. Take those from app config and env vars in `cloud-run.tf` (`env` blocks, `*_URL` values) and the Pub/Sub publisher IAM grants. Note in the `%% source:` header which file each kind of edge came from.

## Step 5 — Write the `.mmd`

- First line `%% source: infra/<files used>.tf, ADRs …`, then `flowchart LR`.
- Use one GCP project subgraph, and inside it only the tier subgraphs that carry meaning: edge tier, internal tier, jobs, data layer. External actors and SaaS (Cloudflare, Primer, SolidGate, GitHub Actions, Google Cloud Observability) go outside it.
- Labels state the Terraform-visible fact the reader needs, such as ingress setting, `TRUSTED_CLIENT_CERTIFICATE_REQUIRED` or no public IP. Do not paste resource addresses.
- When updating `05-deployment.mmd`, keep existing node ids and edit only what changed, so the diff stays local.
- For a new slice file, add its row to the diagram table in `.architecture/ARCHITECTURE.md`.

## Step 6 — Verify and report

```bash
~/.claude/skills/infra-diagram/scripts/render.sh .architecture/05-deployment.mmd "$SCRATCH/05-deployment.svg"
```

`render.sh` runs a pinned `@mermaid-js/mermaid-cli` with `--no-sandbox`. Ubuntu's AppArmor blocks Chromium's user-namespace sandbox, and the input is our own file. A non-zero exit means the diagram does not parse. Open the SVG (Read the file) and look at it.

Then check:

1. **Coverage** — every type in `types.txt` has a fate from Step 3.
2. **Traceability** — every node maps to at least one `inventory.txt` line. Every edge maps to an `edges.txt` line, an IAM grant or a `cloud-run.tf` env var.
3. **No orphans** — every node has at least one edge.
4. **Env correctness** — every flag-gated part matches the Step 2 table for the environment(s) drawn.

Report to the user:

- the file written and the path of the rendered SVG
- the resource types you omitted, and why
- any drift found between the old diagram and Terraform, for example a service in `local.services` that was missing from 05, or a node with no Terraform behind it
