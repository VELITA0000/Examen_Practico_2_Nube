  # Examen práctico 2 — API de ventas en Kubernetes

  ## Descripcion

  Cuatro microservicios en **Kubernetes** con **AWS** (RDS PostgreSQL, SQS, S3, SNS, Secrets Manager).


  ## Despliegue

  Abrir bash

  **Ver recursos**     
  ```git  --version```     
  ```kubectl version --client```   
  ```eksctl version```     
  ```psql --version```     
  ```aws --version```  

  **Configurar Credenciales AWS**  
  ```aws configure```

  ```AWS Access Key ID```  
  ```AWS Secret Access Key```  
  ```AWS Session Token```  

  **Obtener AWS_ACCOUNT_ID**         
  ```aws sts get-caller-identity```

  **Dar permisos de ejecucion a scripts**          
  ```chmod +x infrastructure/provision.sh infrastructure/db.sh k8s/render.sh k8s/apply.sh k8s/kubeconfig.sh k8s/create_cluster.sh```

  **Levantar infraestructura**      
  ```./infrastructure/provision.sh```

  Esperar a que la base de datos diga running

  **Exportar path de psql**    
  ```export PATH=$PATH:/c/DEVTOOLS/pgsql/bin```    

  **Base de datos**    
  ```./infrastructure/db.sh schema```  
  ```./infrastructure/db.sh seed```

  **Cargar variables de entorno**  
  ```set -a && source .env && set +a```

  **Construir**        
  ```UH="${DOCKERHUB_USERNAME}"```

  **Construir imagenes**   
  ```docker build -t "${UH}/examen2-api:latest" -f services/api/Dockerfile services/api```     
  ```docker build -t "${UH}/examen2-receipt-worker:latest" -f services/receipt-worker/Dockerfile services/receipt-worker```    
  ```docker build -t "${UH}/examen2-pdf-generator:latest" -f services/pdf-generator/Dockerfile services/pdf-generator```   
  ```docker build -t "${UH}/examen2-notifier:latest" -f services/notifier/Dockerfile services/notifier```     

  **Subir imagenes a docker hub**  
  ```docker login```   
  ```docker push "${UH}/examen2-api:latest"```     
  ```docker push "${UH}/examen2-receipt-worker:latest"```  
  ```docker push "${UH}/examen2-pdf-generator:latest"```   
  ```docker push "${UH}/examen2-notifier:latest"```

  **Crear el cluster**     
  ```cd k3s-cluster```     
  ```terraform init```    
  ```terraform validate   # opcional; debe decir Success```   
  ```terraform apply -auto-approve```     
  ```cd ..```     

  Esperar a que salgan datos de lo construido

  **Configurar kubectl**   
  ```terraform output -raw ssh_private_key > k3s.pem```    
  ```chmod 600 k3s.pem```  
  ```CONTROLLER_IP=$(terraform output -raw controller_public_ip)```    
  ```echo "Controller: $CONTROLLER_IP"```  

  Actualizar valor de CONTROLLER_IP
  ```API_PUBLIC_BASE_URL=http://<CONTROLLER_IP>:30080```   

  ```mkdir -p ~/.kube```   
  ```ssh -i k3s.pem -o StrictHostKeyChecking=accept-new ubuntu@"$CONTROLLER_IP" \
    "sudo cat /etc/rancher/k3s/k3s.yaml" | sed "s/127.0.0.1/$CONTROLLER_IP/g" > ~/.kube/config-examen2-k3s
  ```

  ```export KUBECONFIG="$HOME/.kube/config-examen2-k3s"```     
  ```kubectl get nodes```

  Se deben ver 2 nodos ready

  **Establecer configuracion**     
  ```cd..```   
  ```./k8s/render.sh```

  **Desplegar**    
  ```kubectl apply -f k8s/generated/deploy.yamlh```

  **Ver servicios desplegados en su propio contenedor**    
  ```kubectl get pods -n examen2```

  Esperar a que todos esten ready y running

  **Borrar contenedor de recursos**    
  ```kubectl delete namespace examen2```


  ## Pruebas

  **Limpiar base de datos**        
  ```
  cd "/d/VSCODE/ITESO/DESARROLLO EN LA NUBE/EXAMEN/Examen_Practico_2"
  set -a && source .env && set +a
  export PGPASSWORD="${RDS_MASTER_PASSWORD}"
  ENDPOINT="$(aws rds describe-db-instances \
    --db-instance-identifier "${RDS_INSTANCE_ID}" \
    --region "${AWS_REGION}" \
    --query 'DBInstances[0].Endpoint.Address' --output text)"
  ```

  ```
  psql -h "${ENDPOINT}" -U "${RDS_MASTER_USER}" -d "${RDS_DB_NAME}" -c \
    "TRUNCATE contenido_nota, notas_venta, domicilios_clientes, productos, clientes RESTART IDENTITY CASCADE;"
  ```

  **Volver a poblar**      
  ```./infrastructure/db.sh seed```

  **Salud de api**     
  ```curl -sS "${BASE}/health" | python -m json.tool```

  **Ver clientes**     
  ```curl -sS "${BASE}/clientes" | python -m json.tool```

  **Ver domicilios de cliente 1**  
  ```curl -sS "${BASE}/domicilios/cliente/1" | python -m json.tool```

  **Ver productos**    
  ```curl -sS "${BASE}/productos"```

  **Nota de venta simple**     
  ```
  curl -sS -X POST "${BASE}/notas-venta" \
    -H "Content-Type: application/json" \
    -d '{
      "cliente_id": 1,
      "direccion_facturacion_id": 1,
      "direccion_envio_id": 2,
      "contenido": [
        {"producto_id": 1, "cantidad": 1, "precio_unitario": 15000.00}
      ]
    }'
  ```

  **Nota de venta con mas productos**  
  ```
  curl -sS -X POST "${BASE}/notas-venta" \
    -H "Content-Type: application/json" \
    -d '{
      "cliente_id": 1,
      "direccion_facturacion_id": 1,
      "direccion_envio_id": 2,
      "contenido": [
        {"producto_id": 1, "cantidad": 1, "precio_unitario": 15000.00},
        {"producto_id": 2, "cantidad": 1, "precio_unitario": 3500.00},
        {"producto_id": 3, "cantidad": 2, "precio_unitario": 850.00}
      ]
    }'
  ```

  **Ver notas de venta**   
  ```curl -sS "${BASE}/notas-venta/1" | python -m json.tool```   
  ```curl -sS "${BASE}/notas-venta/2" | python -m json.tool```  

  **Logs del worker**     
  ```kubectl logs -n examen2 deployment/receipt-worker --tail=100```

  **Logs del generador de pdf**    
  ```kubectl logs -n examen2 deployment/pdf-generator --tail=80```

  **Logs del notifier**    
  ```kubectl logs -n examen2 deployment/notifier --tail=80```

  Ver desde el correo la nota de venta

  **Descargar nota de venta**  
  ```curl -sS -o nota.pdf "${BASE}/descargar-nota/<FOLIO>"```

  **Agregar producto a nota existente**    
  ```curl -sS "${BASE}/notas-venta/2" | python -m json.tool```  

  ```
  curl -sS -X POST "${BASE}/notas-venta/contenido" \
    -H "Content-Type: application/json" \
    -d "{\"nota_id\": 2, \"producto_id\": 2, \"cantidad\": 2, \"precio_unitario\": 3500}"
  ```

  ```curl -sS "${BASE}/notas-venta/2" | python -m json.tool```  