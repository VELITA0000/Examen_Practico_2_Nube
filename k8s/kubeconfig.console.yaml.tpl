# Generado por build_kubeconfig_console.sh (sin aws eks update-kubeconfig).
apiVersion: v1
kind: Config
clusters:
- cluster:
    server: ${EKS_API_SERVER}
    certificate-authority-data: ${EKS_CLUSTER_CA_DATA}
  name: ${CONTEXT_NAME}
contexts:
- context:
    cluster: ${CONTEXT_NAME}
    user: ${CONTEXT_NAME}
  name: ${CONTEXT_NAME}
current-context: ${CONTEXT_NAME}
users:
- name: ${CONTEXT_NAME}
  user:
    exec:
      apiVersion: client.authentication.k8s.io/v1beta1
      command: aws
      args:
      - eks
      - get-token
      - --region
      - ${AWS_REGION}
      - --cluster-name
      - ${EKS_CLUSTER_NAME}
      - --output
      - json
      env: null
      interactiveMode: IfAvailable
      provideClusterInfo: false
