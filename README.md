# hextris - infra
1. Create a free Azure account w/200usd of free credits. https://azure.microsoft.com/en-us/pricing/purchase-options/azure-account

2. git clone the main hextris repository, and make changes to providers.tf

    ```git clone <this repo>```


3. make changes in ```providers.tf``` file to have your state in a remote storage account.
Line 23 storage_account_name - storage account name (create it via portal, then input its name), or could run it locally.
Line 30 ```subscription_id``` - fill in your subscription ID.

4. Terraform the infrastructure, from the cloned folder.
   
    ```terraform init```

    ```terraform plan```

    ```terraform apply```

5. Terraform apply will output an endpoint - test if endpoint has an aspnet app. Same endpoint can be found on the Application Gateway via portal.
for troubleshooting might need to edit Access Policy - bind "Azure Kubernetes Service RBAC Cluster Admin" to your user via portal
for AGIC troubleshooting, need to connect to AKS and check logs on ingress controllers - some permissions might be missing.

    ``` git clone hextris-files repo``` - it has a Dockerfile & files needed to create an image
git clone XXX.

6. Image build and push to ACR:

    ```az acr login --name xxx.azurecr.io```

    ```docker build -t hextris:v1.0.2 .```

    ```docker tag hextris:v1.0.2  myregistry.azurecr.io/hextris:v1.0.2  ```

    ```docker push myregistry.azurecr.io/hextris:v1.0.2```

7. Deploying a chart:
   
    ```git clone XXX```

    in the file ```values.yaml```, on line 3, add correct address to repo ```example.azurecr.io/hextris```

    ```helm install hextris .```
    
    ```k delete ing -n example aspnetapp``` // since this ingress was just for testing
check endpoint - now the hextris should be there.
8. Jenkins - create Service Principal for ACR:
    
    ```az ad sp create-for-rbac  --name jenkins-sp --role AcrPush --scope /subscriptions/<sub_id>/resourceGroups/<rg_id>/providers/Microsoft.ContainerRegistry/registries/<registry> --sdk-auth > sp-auth.json```

    ```cat``` json output and add it to auth in Jenkins (credentials>system>global)

    Add "Azure Kubernetes Service RBAC Cluster Admin" over your AKS to the same SP.