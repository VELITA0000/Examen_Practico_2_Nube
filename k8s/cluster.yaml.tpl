# Genera k8s/generated/cluster.yaml con ./k8s/render.sh (lee .env).
# Requiere AWS_ACCOUNT_ID (12 dígitos) y rol LabRole en esa cuenta.
apiVersion: eksctl.io/v1alpha5
kind: ClusterConfig
metadata:
  name: ${EKS_CLUSTER_NAME}
  region: ${AWS_REGION}
  version: "1.31"
autoModeConfig:
  enabled: false
iam:
  serviceRoleARN: arn:aws:iam::${AWS_ACCOUNT_ID}:role/LabRole
managedNodeGroups:
  - name: workers
    instanceType: t3.medium
    minSize: 1
    maxSize: 2
    desiredCapacity: 1
    iam:
      instanceRoleARN: arn:aws:iam::${AWS_ACCOUNT_ID}:role/LabRole
