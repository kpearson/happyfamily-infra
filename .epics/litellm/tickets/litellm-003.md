# Create EFS Filesystem and Populate Monitoring Configuration

## Description
Create EFS filesystem for Prometheus/Grafana persistent storage with access points and populate with initial configuration files.

Key functions:
- create_efs_filesystem(name: str, encrypted: bool = True, lifecycle_policy: str = "30_DAYS") -> FilesystemId: Create encrypted EFS with lifecycle management using aws efs create-file-system
- create_access_point(fs_id: str, path: str, uid: int, gid: int) -> AccessPointId: Configure access point with POSIX permissions using aws efs create-access-point
- populate_prometheus_config(mount_path: str, service_dns: str, scrape_interval: str = "10s") -> ConfigFile: Generate prometheus.yml with service discovery for LiteLLM endpoint

## Dependencies
None

## Acceptance Criteria

### Phase 1: Configuration File Creation and Validation
- [ ] prometheus.yml configuration file created locally at monitoring-config/prometheus.yml
- [ ] prometheus.yml validated with `promtool check config monitoring-config/prometheus.yml` (returns OK, 0 errors)
- [ ] Grafana datasource provisioning file created at monitoring-config/grafana/datasources/prometheus.yaml
- [ ] Grafana dashboard provider file created at monitoring-config/grafana/dashboards/litellm.yaml
- [ ] LiteLLM Grafana dashboard JSON downloaded/created at monitoring-config/grafana/dashboards/litellm.json
- [ ] All configuration files committed to git repository

### Phase 2: AWS RESOURCE CREATION (REQUIRED - NOT JUST SCRIPTS)
- [ ] EFS filesystem created in AWS: `aws efs create-file-system --profile happyfamily --region us-west-2 --creation-token monitoring-efs-prod --encrypted --tags Key=Name,Value=monitoring-efs-prod`
- [ ] EFS filesystem ID captured and verified: `aws efs describe-file-systems --profile happyfamily --region us-west-2 --query 'FileSystems[?Name==\`monitoring-efs-prod\`].FileSystemId'` returns filesystem ID
- [ ] EFS mount targets created in all private subnets: `aws efs create-mount-target --profile happyfamily --region us-west-2` executed for each subnet
- [ ] Three EFS access points created:
  - `aws efs create-access-point --profile happyfamily --region us-west-2` for prometheus-data (uid=1000, gid=1000, path=/prometheus-data)
  - `aws efs create-access-point --profile happyfamily --region us-west-2` for prometheus-config (uid=1000, gid=1000, path=/prometheus-config)
  - `aws efs create-access-point --profile happyfamily --region us-west-2` for grafana-data (uid=472, gid=472, path=/grafana-data)
- [ ] Access points verified: `aws efs describe-access-points --profile happyfamily --region us-west-2` shows 3 access points with correct permissions

### Phase 3: FILE POPULATION (REQUIRED - ACTUAL FILE OPERATIONS ON EFS)
- [ ] SSH to bastion: `ssh ec2-user@16.144.41.74`
- [ ] EFS mounted on bastion: `sudo mount -t efs -o tls <filesystem-id>:/ /mnt/efs`
- [ ] Prometheus config directory created: `sudo mkdir -p /mnt/efs/prometheus-config`
- [ ] Prometheus data directory created: `sudo mkdir -p /mnt/efs/prometheus-data`
- [ ] Grafana directory structure created: `sudo mkdir -p /mnt/efs/grafana-data/{provisioning/{datasources,dashboards},dashboards}`
- [ ] prometheus.yml copied to EFS: `sudo cp monitoring-config/prometheus.yml /mnt/efs/prometheus-config/`
- [ ] Grafana datasource file copied: `sudo cp monitoring-config/grafana/datasources/prometheus.yaml /mnt/efs/grafana-data/provisioning/datasources/`
- [ ] Grafana dashboard provider copied: `sudo cp monitoring-config/grafana/dashboards/litellm.yaml /mnt/efs/grafana-data/provisioning/dashboards/`
- [ ] LiteLLM dashboard copied: `sudo cp monitoring-config/grafana/dashboards/litellm.json /mnt/efs/grafana-data/dashboards/`
- [ ] Prometheus directory permissions set: `sudo chown -R 1000:1000 /mnt/efs/prometheus-*`
- [ ] Grafana directory permissions set: `sudo chown -R 472:472 /mnt/efs/grafana-data`

### Phase 4: Verification (Proves Files Are On EFS)
- [ ] EFS files verified: `sudo ls -lah /mnt/efs/prometheus-config/prometheus.yml` shows file with 1000:1000 ownership
- [ ] Grafana provisioning files verified:
  - `sudo ls -lah /mnt/efs/grafana-data/provisioning/datasources/prometheus.yaml` exists with 472:472
  - `sudo ls -lah /mnt/efs/grafana-data/provisioning/dashboards/litellm.yaml` exists with 472:472
  - `sudo ls -lah /mnt/efs/grafana-data/dashboards/litellm.json` exists with 472:472
- [ ] File contents verified (spot check): `sudo cat /mnt/efs/prometheus-config/prometheus.yml` shows correct scrape config for litellm.prod.happyfamily.local:4000

### Deliverable
POPULATED EFS FILESYSTEM in AWS with all configuration files in place and correct permissions, not just local configuration files or setup scripts.

## Technical Notes
- Performance Mode: General Purpose, Throughput Mode: Bursting
- Lifecycle Management: 30 days to Infrequent Access
- Directory structure: /prometheus-config, /prometheus-data, /grafana-data
- Grafana provisioning structure: /var/lib/grafana/provisioning/datasources/, /var/lib/grafana/provisioning/dashboards/, /var/lib/grafana/dashboards/
- Prometheus config uses DNS-based service discovery: litellm.prod.happyfamily.local:4000
- Import LiteLLM dashboard from litellm/cookbook/grafana_dashboard/dashboard_v2/
