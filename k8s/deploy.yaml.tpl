apiVersion: v1
kind: Namespace
metadata:
  name: examen2
---
apiVersion: v1
kind: ConfigMap
metadata:
  name: examen2-config
  namespace: examen2
data:
  AWS_REGION: "${AWS_REGION}"
  AWS_DEFAULT_REGION: "${AWS_REGION}"
  DB_PORT: "5432"
  PDF_GENERATOR_URL: "http://pdf-generator:8080"
  NOTIFIER_URL: "http://notifier:8080"
  API_PUBLIC_BASE_URL: "${API_PUBLIC_BASE_URL}"
  SECRET_ID_DB_HOST: "${EXPEDIENTE}-examen2-db-host"
  SECRET_ID_DB_USER: "${EXPEDIENTE}-examen2-db-user"
  SECRET_ID_DB_PASSWORD: "${EXPEDIENTE}-examen2-db-password"
  SECRET_ID_DB_NAME: "${EXPEDIENTE}-examen2-db-name"
  SECRET_ID_S3_BUCKET: "${EXPEDIENTE}-examen2-s3-bucket"
  SECRET_ID_SQS_QUEUE_URL: "${EXPEDIENTE}-examen2-sqs-queue-url"
  SECRET_ID_SNS_TOPIC_ARN: "${EXPEDIENTE}-examen2-sns-topic-arn"
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api
  namespace: examen2
spec:
  replicas: 1
  selector:
    matchLabels:
      app: api
  template:
    metadata:
      labels:
        app: api
    spec:
      containers:
        - name: api
          image: ${DOCKERHUB_USERNAME}/examen2-api:latest
          ports:
            - containerPort: 8000
          envFrom:
            - configMapRef:
                name: examen2-config
          readinessProbe:
            httpGet:
              path: /health
              port: 8000
            initialDelaySeconds: 15
            periodSeconds: 10
          livenessProbe:
            httpGet:
              path: /health
              port: 8000
            initialDelaySeconds: 30
            periodSeconds: 20
---
apiVersion: v1
kind: Service
metadata:
  name: api
  namespace: examen2
spec:
  type: LoadBalancer
  selector:
    app: api
  ports:
    - port: 80
      targetPort: 8000
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: receipt-worker
  namespace: examen2
spec:
  replicas: 1
  selector:
    matchLabels:
      app: receipt-worker
  template:
    metadata:
      labels:
        app: receipt-worker
    spec:
      containers:
        - name: receipt-worker
          image: ${DOCKERHUB_USERNAME}/examen2-receipt-worker:latest
          envFrom:
            - configMapRef:
                name: examen2-config
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: pdf-generator
  namespace: examen2
spec:
  replicas: 1
  selector:
    matchLabels:
      app: pdf-generator
  template:
    metadata:
      labels:
        app: pdf-generator
    spec:
      containers:
        - name: pdf-generator
          image: ${DOCKERHUB_USERNAME}/examen2-pdf-generator:latest
          ports:
            - containerPort: 8080
          envFrom:
            - configMapRef:
                name: examen2-config
          readinessProbe:
            httpGet:
              path: /health
              port: 8080
            initialDelaySeconds: 10
            periodSeconds: 10
          livenessProbe:
            httpGet:
              path: /health
              port: 8080
            initialDelaySeconds: 20
            periodSeconds: 20
---
apiVersion: v1
kind: Service
metadata:
  name: pdf-generator
  namespace: examen2
spec:
  type: ClusterIP
  selector:
    app: pdf-generator
  ports:
    - port: 8080
      targetPort: 8080
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: notifier
  namespace: examen2
spec:
  replicas: 1
  selector:
    matchLabels:
      app: notifier
  template:
    metadata:
      labels:
        app: notifier
    spec:
      containers:
        - name: notifier
          image: ${DOCKERHUB_USERNAME}/examen2-notifier:latest
          ports:
            - containerPort: 8080
          envFrom:
            - configMapRef:
                name: examen2-config
          readinessProbe:
            httpGet:
              path: /health
              port: 8080
            initialDelaySeconds: 10
            periodSeconds: 10
          livenessProbe:
            httpGet:
              path: /health
              port: 8080
            initialDelaySeconds: 20
            periodSeconds: 20
---
apiVersion: v1
kind: Service
metadata:
  name: notifier
  namespace: examen2
spec:
  type: ClusterIP
  selector:
    app: notifier
  ports:
    - port: 8080
      targetPort: 8080
