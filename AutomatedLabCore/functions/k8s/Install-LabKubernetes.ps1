function Install-LabKubernetes {
    [CmdletBinding()]
    param ()

    $requiredBinaries = @('openssl')

    $missingCommands = foreach ($binary in $requiredBinaries) {
        $command = Get-Command -ErrorAction SilentlyContinue -Name $binary
        if ($null -eq $command) { $binary }
    }

    if ($missingCommands) {
        Write-ScreenInfo -Type Error "The following binaries do not exist, cannot continue setting up Kubernetes: $missingCommands"
        return
    }

    # Kudos to https://github.com/kelseyhightower/kubernetes-the-hard-way for a proper bootstrapping

    <#
    Considerations:
    - Simple Cluster without thousand lab role requirements
      - First node shares NFS mount to other nodes (instead of file server cluster nfs)
      - Cluster uses cacert file, even if LabCA is available (shortcomings of request-labcertificate, as k8s needs to sign certs, acting as an intermediary)
    - Networking, Storage, Container Runtime uses simple defaults containerd, nfs, bridge-networking

    To Dos:
    - Validators!
        - check for uneven CP count and uneven etcd count once supported
        - Check ClusterCidr/ServiceCLusterIpRange collision with Lab Network
        - LInux only check...

    Future improvements:
    - Custom csi, cni, cri, prepared already with install snippets
    - Custom Storage Classes? LimitRanges?
    - MetalLB load balancer class?

    Version     = '[string] Version to use, defaults to 1.37.2'
    ClusterName = '[string] Name of the cluster. Defaults to "kubernetes"'
    NodeRole    = '[string] Node role. Either ControlPlane or Worker. Might be extended for future use such as etcd, ...'
    CriType     = '[string] Container Runtime Interface, currently only containerd is supported'
    CniType     = '[string] Cluster Network Interface, currently only Bridge is supported'
    CsiType     = '[string] Cluster Storage Interface, currently only SMB is supported'
    #>

    $caConfTemplate = @'
[req]
distinguished_name = req_distinguished_name
prompt             = no
x509_extensions    = ca_x509_extensions

[ca_x509_extensions]
basicConstraints = CA:TRUE
keyUsage         = cRLSign, keyCertSign

[req_distinguished_name]
C   = US
ST  = Washington
L   = Seattle
CN  = CA

[admin]
distinguished_name = admin_distinguished_name
prompt             = no
req_extensions     = default_req_extensions

[admin_distinguished_name]
CN = admin
O  = system:masters

# Service Accounts
#
# The Kubernetes Controller Manager leverages a key pair to generate
# and sign service account tokens as described in the
# [managing service accounts](https://kubernetes.io/docs/admin/service-accounts-admin/)
# documentation.

[service-accounts]
distinguished_name = service-accounts_distinguished_name
prompt             = no
req_extensions     = default_req_extensions

[service-accounts_distinguished_name]
CN = service-accounts

# Kube Proxy Section
[kube-proxy]
distinguished_name = kube-proxy_distinguished_name
prompt             = no
req_extensions     = kube-proxy_req_extensions

[kube-proxy_req_extensions]
basicConstraints     = CA:FALSE
extendedKeyUsage     = clientAuth, serverAuth
keyUsage             = critical, digitalSignature, keyEncipherment
nsCertType           = client
nsComment            = "Kube Proxy Certificate"
subjectAltName       = DNS:kube-proxy, IP:127.0.0.1
subjectKeyIdentifier = hash

[kube-proxy_distinguished_name]
CN = system:kube-proxy
O  = system:node-proxier
C  = US
ST = Washington
L  = Seattle


# Controller Manager
[kube-controller-manager]
distinguished_name = kube-controller-manager_distinguished_name
prompt             = no
req_extensions     = kube-controller-manager_req_extensions

[kube-controller-manager_req_extensions]
basicConstraints     = CA:FALSE
extendedKeyUsage     = clientAuth, serverAuth
keyUsage             = critical, digitalSignature, keyEncipherment
nsCertType           = client
nsComment            = "Kube Controller Manager Certificate"
subjectAltName       = DNS:kube-controller-manager, IP:127.0.0.1
subjectKeyIdentifier = hash

[kube-controller-manager_distinguished_name]
CN = system:kube-controller-manager
O  = system:kube-controller-manager
C  = US
ST = Washington
L  = Seattle


# Scheduler
[kube-scheduler]
distinguished_name = kube-scheduler_distinguished_name
prompt             = no
req_extensions     = kube-scheduler_req_extensions

[kube-scheduler_req_extensions]
basicConstraints     = CA:FALSE
extendedKeyUsage     = clientAuth, serverAuth
keyUsage             = critical, digitalSignature, keyEncipherment
nsCertType           = client
nsComment            = "Kube Scheduler Certificate"
subjectAltName       = DNS:kube-scheduler, IP:127.0.0.1
subjectKeyIdentifier = hash

[kube-scheduler_distinguished_name]
CN = system:kube-scheduler
O  = system:system:kube-scheduler
C  = US
ST = Washington
L  = Seattle

[default_req_extensions]
basicConstraints     = CA:FALSE
extendedKeyUsage     = clientAuth
keyUsage             = critical, digitalSignature, keyEncipherment
nsCertType           = client
nsComment            = "Admin Client Certificate"
subjectKeyIdentifier = hash
'@

    $caConfApiTemplate = @'
[kube-api-server]
distinguished_name = kube-api-server_distinguished_name
prompt             = no
req_extensions     = kube-api-server_req_extensions

[kube-api-server_req_extensions]
basicConstraints     = CA:FALSE
extendedKeyUsage     = clientAuth, serverAuth
keyUsage             = critical, digitalSignature, keyEncipherment
nsCertType           = client, server
nsComment            = "Kube API Server Certificate"    
subjectAltName       = @kube-api-server_alt_names
subjectKeyIdentifier = hash

[kube-api-server_distinguished_name]
CN = kubernetes
C  = US
ST = Washington
L  = Seattle

[kube-api-server_alt_names]
IP.0  = 127.0.0.1
SERVERIP
SERVICEIP
DNS.0 = kubernetes
DNS.1 = kubernetes.default
DNS.2 = kubernetes.default.svc
DNS.3 = kubernetes.default.svc.cluster
DNS.4 = kubernetes.svc.cluster.local
'@

    $caConfWorkerTemplate = @'
[NODENAME]
distinguished_name = NODENAME_distinguished_name
prompt             = no
req_extensions     = NODENAME_req_extensions

[NODENAME_req_extensions]
basicConstraints     = CA:FALSE
extendedKeyUsage     = clientAuth, serverAuth
keyUsage             = critical, digitalSignature, keyEncipherment
nsCertType           = client
nsComment            = "NODENAME Certificate"
subjectAltName       = DNS:NODENAME, DNS:NODEFQDN, IP:127.0.0.1
subjectKeyIdentifier = hash

[NODENAME_distinguished_name]
CN = system:node:NODENAME
O  = system:nodes
C  = US
ST = Washington
L  = Seattle
'@

    Write-ScreenInfo "Retrieving Kubernetes role machines..."
    $machines = Get-LabVM -Role Kubernetes -IncludeLinux
    if (-not $machines) {
        Write-Warning "No machines with the 'Kubernetes' role found. Exiting."
        return
    }

    Write-ScreenInfo "Preparing software packages"
    Invoke-LabCommand -UseLocalCredential -ActivityName 'Package installation' -ComputerName $machines -ScriptBlock {
        $folders = @(
            '/etc/cni/net.d'
            '/opt/cni/bin'
            '/var/lib/kubelet'
            '/var/lib/kube-proxy'
            '/var/lib/kubernetes'
            '/var/run/kubernetes'
            '/etc/containerd/'
        )
 
        $null = New-Item -ItemType Directory -Force -Path $folders

        if (Get-Command dnf -ErrorAction SilentlyContinue) {
            $null = sudo dnf install -y nfs-utils libnfsidmap sssd-nfs-idmap socat conntrack ipset kmod 2>&1
        }
        elseif (Get-Command apt-get -ErrorAction SilentlyContinue) {
            $null = sudo apt-get install -y nfs-kernel-server nfs-common socat conntrack ipset kmod 2>&1
        }
        elseif (Get-Command zypper) {
            $null = sudo zypper in nfs-kernel-server nfs-common socat conntrack ipset kmod 2>&1
        }
    } -NoDisplay

    Write-ScreenInfo "Provisioning Certificates"

    $caKeyPath = Join-Path (Get-LabSourcesLocation -Local) "SoftwarePackages/Kubernetes/ca.key"
    $confPath = [IO.Path]::ChangeExtension($caKeyPath, ".conf")
    $caCertPath = [IO.Path]::ChangeExtension($caKeyPath, ".crt")
    if (-not (Test-Path $caKeyPath)) {
        $caConfTemplate | Set-Content -Path $confPath -Force
        $null = openssl genrsa -out $caKeyPath 4096
        $null = openssl req -x509 -new -sha512 -noenc -key $caKeyPath -days 3653 -config $confPath -out $caCertPath

        foreach ($centralComponent in @("admin", "kube-proxy", "kube-scheduler", "kube-controller-manager", "service-accounts")) {
            $nodeKeyPath = Join-Path (Get-LabSourcesLocation -Local) "SoftwarePackages/Kubernetes/$centralComponent.key"
            $nodeCertPath = [IO.Path]::ChangeExtension($nodeKeyPath, ".crt")
            $nodeCsrPath = [IO.Path]::ChangeExtension($nodeKeyPath, ".csr")

            $null = openssl genrsa -quiet -out $nodeKeyPath 4096
            $null = openssl req -quiet -new -key $nodeKeyPath -sha256 -config $confPath -section $centralComponent -out $nodeCsrPath
            $null = openssl x509 -req -days 3653 -in $nodeCsrPath -copy_extensions copyall -sha256 -CA $caCertPath -CAkey $caKeyPath -CAcreateserial -out $nodeCertPath 2>&1
        }
    }

    $controlPlaneCount = 4 # Starting with DNS.5 and DNS.6
    foreach ($machine in $machines) {
        $machineProperties = ($machine.Roles | Where-Object Name -eq 'Kubernetes').Properties
        $nodeRole = $machineProperties['NodeRole']
        $nodeKeyPath = Join-Path (Get-Lab).LabPath "$machine.key"
        $nodeConfPath = [IO.Path]::ChangeExtension($nodeKeyPath, ".conf")
        $nodeCertPath = [IO.Path]::ChangeExtension($nodeKeyPath, ".crt")
        $nodeCsrPath = [IO.Path]::ChangeExtension($nodeKeyPath, ".csr")

        if ($nodeRole -ne 'ControlPlane') {
            $worker = $caConfWorkerTemplate.Replace('NODENAME', $machine.Name.ToLower()).Replace('NODEFQDN', $machine.FQDN.ToLower())
            $worker | Set-Content -Path $nodeConfPath

            $null = openssl genrsa -quiet -out $nodeKeyPath 4096
            $null = openssl req -quiet -new -key $nodeKeyPath -sha256 -config $nodeConfPath -section $machine.Name.ToLower() -out $nodeCsrPath
            $null = openssl x509 -req -days 3653 -in $nodeCsrPath -copy_extensions copyall -sha256 -CA $caCertPath -CAkey $caKeyPath -CAcreateserial -out $nodeCertPath 2>&1

            $paths = @(
                $caCertPath,
                $nodeCertPath,
                $nodeKeyPath
                (Get-Item (Join-Path (Get-LabSourcesLocation -Local) "SoftwarePackages/Kubernetes/*.crt") ).FullName
                (Get-Item (Join-Path (Get-LabSourcesLocation -Local) "SoftwarePackages/Kubernetes/*.key")).FullName
            ) | Sort-Object -Unique
            Copy-LabFileItem -Path $paths  -DestinationFolderPath /var/lib/kubelet -ComputerName $machine
            Invoke-LabCommand -UseLocalCredential -ActivityName 'Kubelet Certificate provisioning' $machine -Variable (Get-Variable machine) {
                Move-Item /var/lib/kubelet/$($machine.Name).crt /var/lib/kubelet/kubelet.crt -Force
                Move-Item /var/lib/kubelet/$($machine.Name).key /var/lib/kubelet/kubelet.key -Force
            } -NoDisplay
            continue
        }

        [System.Text.StringBuilder]$apiServer = $caConfApiTemplate
        $controlPlaneCount++
        $null = $apiServer.Append("`nDNS.$controlPlaneCount = $($machine.FQDN)")
        $controlPlaneCount++
        $null = $apiServer.Append("`nDNS.$controlPlaneCount = $($machine.FQDN.ToLower())")
        $controlPlaneCount++
        $null = $apiServer.Append("`nDNS.$controlPlaneCount = api-server.$($machine.DomainName)")
        $nodeIp = $machine.IpV4Address
        $serviceClusterIpRange = $machineProperties['ServiceClusterIpRange'] 
        if (-not $serviceClusterIpRange) {
            $serviceClusterIpRange = '10.32.0.0/24'
        }
        $networkRange = Get-NetworkRange -IPAddress $serviceClusterIpRange.Split('/')[0] -SubnetMask $serviceClusterIpRange.Split('/')[1]
        $apiServer.ToString().Replace('SERVERIP', "IP.1 = $nodeIp").Replace('SERVICEIP', "IP.2 = $($networkRange[0])") | Set-Content -Path $nodeConfPath
        $null = openssl genrsa -quiet -out $nodeKeyPath 4096
        $null = openssl req -quiet -new -key $nodeKeyPath -sha256 -config $nodeConfPath -section "kube-api-server" -out $nodeCsrPath
        $null = openssl x509 -req -days 3653 -in $nodeCsrPath -copy_extensions copyall -sha256 -CA $caCertPath -CAkey $caKeyPath -CAcreateserial -out $nodeCertPath 2>&1

        $paths = @(
            $nodeCertPath
            $nodeKeyPath
            (Get-Item (Join-Path (Get-LabSourcesLocation -Local) "SoftwarePackages/Kubernetes/*.crt") ).FullName
            (Get-Item (Join-Path (Get-LabSourcesLocation -Local) "SoftwarePackages/Kubernetes/*.key")).FullName
        ) | Sort-Object -Unique

        Copy-LabFileItem -Path $paths -DestinationFolderPath /var/lib/kubernetes -ComputerName $machine
        Invoke-LabCommand -UseLocalCredential $machine -Variable (Get-Variable machine) {
            Remove-Item '/var/lib/kubernetes/kube-api-server.crt', '/var/lib/kubernetes/kube-api-server.key' -ErrorAction SilentlyContinue
            Rename-Item "/var/lib/kubernetes/$($machine.Name).crt" -NewName kube-api-server.crt
            Rename-Item "/var/lib/kubernetes/$($machine.Name).key" -NewName kube-api-server.key
        } -NoDisplay
    }

    $versions = $machines | Group-Object {
        $v = ($_.Roles | Where-Object Name -eq 'Kubernetes').Properties['Version'] 
        if ($v) { $v } else { "1.37.2" }
    } | Sort-Object Name

    # Bootstrap stuff
    foreach ($kubernetesVersion in $versions) {
        [version]$versionFull = $kubernetesVersion.Name
        $versionMajorMinor = '{0}.{1}.0' -f $versionFull.Major, $versionFull.Minor
        
        Write-ScreenInfo -Message "Downloading and distributing required binaries for v$versionFull"

        foreach ($entry in (Get-LabConfigurationItem -Name KubernetesComponentUrls).GetEnumerator()) {
            $uri = $entry.Value.Replace('KUBEVERSION_MAJORMINOR', $versionMajorMinor.ToString()).Replace('KUBEVERSION', $versionFull.ToString())
            $destination = "$labSources/SoftwarePackages/Kubernetes/$($kubernetesVersion.Name)/"
            $null = New-Item -ItemType Directory -Path $destination -Force -ErrorAction SilentlyContinue
            $theFile = Get-LabInternetFile -Uri $uri -Path $destination -PassThru

            if ($entry.Key -eq 'kubectl' -and $IsWindows -or $PSVersionTable.PSVersion.Major -le 5) {
                $winUri = "$uri.exe".Replace('linux','windows')
                Get-LabInternetFile -Uri $winUri -Path $destination -NoDisplay
            }

            Copy-LabFileItem -ComputerName $kubernetesVersion.Group -Path $theFile.FullName -DestinationFolderPath '/usr/local/bin'
        }

        foreach ($entry in (Get-LabConfigurationItem -Name KubernetesVersionedComponentUrls).GetEnumerator()) {
            $uri = $entry.Value.Uri.Replace('KUBEVERSION_MAJORMINOR', $versionMajorMinor.ToString()).Replace('KUBEVERSION', $versionFull.ToString())
            $destination = "$labSources/SoftwarePackages/Kubernetes/$($kubernetesVersion.Name)/$($entry.Key)"
            $null = New-Item -ItemType Directory -Path $destination -Force -ErrorAction SilentlyContinue
            $theFile = Get-LabInternetFile -Uri $uri -Path $destination -PassThru
            $localPath = $theFile.FullName

            if ($entry.Value.Decompress -and $theFile.FullName -like '*.zip') {
                Expand-Archive -Path $localPath -DestinationPath $destination -Force
                $localPath = $destination
            } elseif ($entry.Value.Decompress -and (Get-Command tar -ErrorAction SilentlyContinue)) {
                tar -xzf $localPath -C $destination
            }

            if (-not $entry.Value.SkipCopy) {
                Copy-LabFileItem -ComputerName $kubernetesVersion.Group -Path $localPath  -DestinationFolderPath '/tmp'
            }

            if ($entry.Value.DecompressOnVm) {
                Invoke-LabCommand -UseLocalCredential -ActivityName "Decompressing $($theFile.FileName)" -Variable (Get-Variable theFile) -ComputerName $kubernetesVersion.Group -ScriptBlock {
                    $destination = New-TemporaryDirectory -Prefix al
                    tar -xzf "/tmp/$($theFile.FileName)" -C $destination
                } -NoDisplay
            }

            if ($entry.Value.PostScript -is [scriptblock]) {
                Invoke-LabCommand -UseLocalCredential -ActivityName "Running $($theFile.FileName) postscript" -Variable (Get-Variable theFile) -ComputerName $kubernetesVersion.Group -ScriptBlock $entry.Value.PostScript -NoDisplay
                Invoke-LabCommand -UseLocalCredential -ActivityName "Removing $($theFile.FileName) downloaded archive and extracted files" -NoDisplay -ComputerName $kubernetesVersion.Group -ScriptBlock { 
                    if (-not $destination) { return }
                    Remove-Item $destination -Recurse -Force -ErrorAction SilentlyContinue
                }
            }
        }
    }


    Invoke-LabCommand -UseLocalCredential -ActivityName 'Mark binaries as executable and restore SELinux contexts' -NoDisplay -ComputerName $machines -ScriptBlock {
        if (Get-Command restorecon -ErrorAction SilentlyContinue) {
            chmod +x /usr/local/bin/*
            chown root:root /usr/local/bin/*
            restorecon -RFvv /usr/local/bin

            chmod +x /usr/local/sbin/*
            chown root:root /usr/local/sbin/*
            restorecon -RFvv /usr/local/sbin
        }
    }

    $groups = $machines | Group-Object { ($_.Roles | Where-Object Name -eq 'Kubernetes').Properties['NodeRole'] } -AsHashTable -AsString

    Write-ScreenInfo "Installing Kubernetes Control Plane"
    foreach ($machine in $groups['ControlPlane']) {
        $roleParams = ($machine.Roles | Where-Object Name -eq 'Kubernetes').Properties
        $clusterName = $roleParams['ClusterName']
        $clusterCidr = $roleParams['ClusterCidr']
        if (-not $clusterCidr) {
            $clusterCidr = '10.200.0.0/16'
        }
        $serviceClusterIpRange = $roleParams['ServiceClusterIpRange'] 
        if (-not $serviceClusterIpRange) {
            $serviceClusterIpRange = '10.32.0.0/24'
        }
        if ($null -eq $clusterName) { $clusterName = 'kubernetes' }
        $kubernetesVersion = $roleParams['Version']
        if (-not $kubernetesVersion) { $kubernetesVersion = "1.37.2" }
        $first = $groups['ControlPlane'][0]

        $systemdTemplates = (Get-LabConfigurationItem -Name KubernetesSystemdTemplates).Clone() # Create clone to replace content
        $kubeConfigs = (Get-LabConfigurationItem -Name KubernetesKubeConfigs).Clone() # Create clone to replace content
        [string[]]$confKeys = $kubeConfigs.Keys
        [string[]]$systemdKeys = $systemdTemplates.Keys
        foreach ($key in $confKeys) {
            $kubeConfigs[$key] = $kubeConfigs[$key].Replace('CLUSTERCIDR', $clusterCidr).Replace('SERVICECIDR', $serviceClusterIpRange).Replace('FIRSTCONTROLPLANEFQDN', $first.Fqdn)
        }
        foreach ($key in $systemdKeys) {
            $systemdTemplates[$key] = $systemdTemplates[$key].Replace('CLUSTERCIDR', $clusterCidr).Replace('SERVICECIDR', $serviceClusterIpRange).Replace('FIRSTCONTROLPLANEFQDN', $first.Fqdn)
        }

        Invoke-LabCommand -UseLocalCredential -Variable (Get-Variable kubeConfigs) -ActivityName 'Creating Control Plane folders' $machine {
            $null = New-Item -ItemType Directory -Path '/etc/kubernetes/config', '/etc/etcd', '/var/lib/etcd' -Force
            chmod 700 /var/lib/etcd
            Copy-Item '/var/lib/kubernetes/kube-api-server.crt', '/var/lib/kubernetes/kube-api-server.key' -Destination /etc/etcd
            # Hardcoded and required in all clusters.
            @'
kind: EncryptionConfiguration
apiVersion: apiserver.config.k8s.io/v1
resources:
  - resources:
      - secrets
    providers:
      - aescbc:
          keys: # Secret is "automatedlabk8s"
            - name: key1
              secret: YXV0b21hdGVkbGFiazhzCg==
      - identity: {}
'@ | Set-Content /var/lib/kubernetes/encryption-config.yaml

            $kubeConfigs.KubeScheduler | Set-Content /etc/kubernetes/config/kube-scheduler.yaml
        } -NoDisplay

        Write-ScreenInfo -Type Verbose -Message "Boostrapping etcd"
        $etcdContent = $systemdTemplates.etcd
        Invoke-LabCommand -UseLocalCredential -Variable (Get-Variable etcdContent) -ActivityName 'Deploying etcd unit' -ComputerName $machine -ScriptBlock {
            $etcdContent | Set-Content /etc/systemd/system/etcd.service
            $Null = systemctl daemon-reload 2>&1
            $Null = systemctl enable etcd 2>&1
            $Null = systemctl start etcd 2>&1
        } -NoDisplay
        
        Invoke-LabCommand -UseLocalCredential -Variable (Get-Variable systemdTemplates, clusterName, clusterCidr, serviceClusterIpRange, first) -ActivityName 'Deploying Kubernetes units' -ComputerName $machine -ScriptBlock {
            kubectl config set-cluster $clusterName  --certificate-authority=/var/lib/kubernetes/ca.crt --embed-certs=true --server=https://$($first.Fqdn):6443 --kubeconfig=/var/lib/kubernetes/kube-controller-manager.kubeconfig
            kubectl config set-credentials system:kube-controller-manager --client-certificate=/var/lib/kubernetes/kube-controller-manager.crt --client-key=/var/lib/kubernetes/kube-controller-manager.key --embed-certs=true --kubeconfig=/var/lib/kubernetes/kube-controller-manager.kubeconfig
            kubectl config set-context default --cluster=$clusterName --user=system:kube-controller-manager  --kubeconfig=/var/lib/kubernetes/kube-controller-manager.kubeconfig
            kubectl config use-context default --kubeconfig=/var/lib/kubernetes/kube-controller-manager.kubeconfig

            kubectl config set-cluster $clusterName --certificate-authority=/var/lib/kubernetes/ca.crt --embed-certs=true --server=https://$($first.Fqdn):6443 --kubeconfig=/var/lib/kubernetes/kube-scheduler.kubeconfig
            kubectl config set-credentials system:kube-scheduler --client-certificate=/var/lib/kubernetes/kube-scheduler.crt --client-key=/var/lib/kubernetes/kube-scheduler.key --embed-certs=true --kubeconfig=/var/lib/kubernetes/kube-scheduler.kubeconfig
            kubectl config set-context default --cluster=$clusterName --user=system:kube-scheduler --kubeconfig=/var/lib/kubernetes/kube-scheduler.kubeconfig
            kubectl config use-context default --kubeconfig=/var/lib/kubernetes/kube-scheduler.kubeconfig

            kubectl config set-cluster $clusterName --certificate-authority=/var/lib/kubernetes/ca.crt --embed-certs=true --server=https://$($first.Fqdn):6443 --kubeconfig=$HOME/admin.kubeconfig
            kubectl config set-credentials admin --client-certificate=/var/lib/kubernetes/admin.crt --client-key=/var/lib/kubernetes/admin.key --embed-certs=true --kubeconfig=$HOME/admin.kubeconfig
            kubectl config set-context default --cluster=$clusterName --user=admin --kubeconfig=$HOME/admin.kubeconfig
            kubectl config use-context default --kubeconfig=$HOME/admin.kubeconfig

            cp $HOME/admin.kubeconfig /tmp/admin.kubeconfig

            foreach ($folder in (Get-ChildItem /home -Directory)) {
                if (Test-Path -Path (Join-Path $folder.FullName admin.kubeconfig)) { continue }
                Copy-Item -Path $HOME/admin.kubeconfig -Destination (Join-Path $folder.FullName admin.kubeconfig)
            }

            $systemdTemplates.KubeApiserver | Set-Content /etc/systemd/system/kube-apiserver.service
            $systemdTemplates.KubeControllerManager | Set-Content /etc/systemd/system/kube-controller-manager.service
            $systemdTemplates.KubeScheduler | Set-Content /etc/systemd/system/kube-scheduler.service

            $null = systemctl daemon-reload 2>&1
            $null = systemctl enable kube-apiserver kube-controller-manager kube-scheduler 2>&1
            $null = systemctl start kube-apiserver kube-controller-manager kube-scheduler 2>&1

            $timeout = (Get-Date).AddMinutes(10)
            $kubeletStatus = systemctl is-active kube-apiserver
            while ($kubeletStatus -ne "active" -and (Get-Date) -le $timeout) {
                Start-Sleep -Seconds 10
                $kubeletStatus = systemctl is-active kube-apiserver
            }

            @'
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  annotations:
    rbac.authorization.kubernetes.io/autoupdate: "true"
  labels:
    kubernetes.io/bootstrapping: rbac-defaults
  name: system:kube-apiserver-to-kubelet
rules:
  - apiGroups:
      - ""
    resources:
      - nodes/proxy
      - nodes/stats
      - nodes/log
      - nodes/spec
      - nodes/metrics
    verbs:
      - "*"
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: system:kube-apiserver
  namespace: ""
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: system:kube-apiserver-to-kubelet
subjects:
  - apiGroup: rbac.authorization.k8s.io
    kind: User
    name: kubernetes
'@ | Set-Content kube-apiserver-to-kubelet.yaml

            $psi = [System.Diagnostics.ProcessStartInfo]::new()
            $psi.Arguments = "apply -f kube-apiserver-to-kubelet.yaml --kubeconfig=$HOME/admin.kubeconfig"
            $psi.FileName = 'kubectl'
            $psi.RedirectStandardOutput = $true
            $psi.RedirectStandardError = $true

            $process = [System.Diagnostics.Process]::new()
            $process.StartInfo = $psi
            $null = $process.Start()
            $process.WaitForExit()
            $exitCode = $process.ExitCode
            $errorMessage = $process.StandardError.ReadToEnd()
        
            $timeout = (Get-Date).AddMinutes(10)
            while ($exitCode -ne 0 -and (Get-Date) -le $timeout) {
                Start-Sleep -Seconds 30
                $null = $process.Start()
                $process.WaitForExit()
                $exitCode = $process.ExitCode
                $errorMessage = $process.StandardError.ReadToEnd()
            }
            
            if ($exitCode -ne 0) { 
                throw "Error deploying Kubelet-RBAC - Worker Node Deployment will not be able to finish. Error: $errorMessage"
            }
        } -NoDisplay

        $session = Get-LabPSSession -ComputerName $machine
        Copy-Item -FromSession $session -Path /tmp/admin.kubeconfig -Destination (Join-Path (Get-Lab).LabPath "admin.kubeconfig")

        Write-ScreenInfo -Type Verbose -Message "Enabling Cluster Storage"
        Invoke-LabCommand -UseLocalCredential $machine -ScriptBlock (Get-LabConfigurationItem -Name KubernetesCsiSnippet) -Variable (Get-Variable first, machine) -NoDisplay
    }
    
    $clusters = $groups['Worker'] | Group-Object {
        $n = ($_.Roles | Where-Object Name -eq 'Kubernetes').Properties['ClusterName'] 
        if ($n) { $n } else { "automatedlab" }
    }
    foreach ($cluster in $clusters) {
        $roleParams = ($cluster.Group[0].Roles | Where-Object Name -eq 'Kubernetes').Properties
        $clusterName = $roleParams['ClusterName']
        $clusterCidr = $roleParams['ClusterCidr']
        if (-not $clusterCidr) {
            $clusterCidr = '10.200.0.0/16'
        }
        $serviceClusterIpRange = $roleParams['ServiceClusterIpRange'] 
        if (-not $serviceClusterIpRange) {
            $serviceClusterIpRange = '10.32.0.0/24'
        }
        if ($null -eq $clusterName) { $clusterName = 'kubernetes' }
        $controlPlanes = $groups['ControlPlane'] | Where-Object {
            $cName = ($_.Roles | Where-Object Name -eq 'Kubernetes').Properties['ClusterName']
            if ($null -eq $cName) { $cName = 'kubernetes' }
            $cName -eq $clusterName
        }
        $first = $controlPlanes | Select-Object -First 1
        $systemdTemplates = (Get-LabConfigurationItem -Name KubernetesSystemdTemplates).Clone() # Create clone to replace content
        $kubeConfigs = (Get-LabConfigurationItem -Name KubernetesKubeConfigs).Clone() # Create clone to replace content
        [string[]]$kubeConfigKeys = $kubeConfigs.Keys
        [string[]]$systemdKeys = $systemdTemplates.Keys
        foreach ($key in $kubeConfigKeys) {
            $kubeConfigs[$key] = $kubeConfigs[$key].Replace('CLUSTERCIDR', $clusterCidr).Replace('SERVICECIDR', $serviceClusterIpRange).Replace('CLUSTERNAME', $clusterName)
        }
        foreach ($key in $systemdKeys) {
            $systemdTemplates[$key] = $systemdTemplates[$key].Replace('CLUSTERCIDR', $clusterCidr).Replace('SERVICECIDR', $serviceClusterIpRange).Replace('CLUSTERNAME', $clusterName)
        }
        $variables = Get-Variable systemdTemplates, clusterName, clusterCidr, serviceClusterIpRange, kubeConfigs, first

        Write-ScreenInfo "Installing $($cluster.Name) Kubernetes Worker Nodes"
        Invoke-LabCommand -UseLocalCredential -ActivityName 'Configuring Cluster Runtime' -ComputerName $cluster.Group -NoDisplay -ScriptBlock (Get-LabConfigurationItem -Name KubernetesCriSnippet) -Variable $variables
        $subnetCounter = 0
        $nodeRoutes = @{}
        foreach ($machine in $cluster.Group) {
            $nodeSubnet = $clusterCidr -replace '(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})\/\d*', "`$1.`$2.$subnetCounter.`$4/24"
            $nodeIp = $machine.IpV4Address
            $nodeRoutes[$machine.Name] = "`$null = ip route add $nodeSubnet via $nodeIp 2>&1"
            Invoke-LabCommand -UseLocalCredential -ActivityName 'Configuring Cluster Networking' -ComputerName $cluster.Group -NoDisplay -ScriptBlock (Get-LabConfigurationItem -Name KubernetesCniSnippet) -Variable ($variables + (Get-Variable nodeSubnet))
            Invoke-LabCommand -UseLocalCredential -ActivityName 'Configuring Control Plane routes' -Variable (Get-Variable nodeSubnet, nodeIp) -ComputerName $controlPlanes -NoDisplay -ScriptBlock {
                $null = ip route add $nodeSubnet via $nodeIp 2>&1
            }
            $subnetCounter++
        }

        foreach ($machine in $cluster.Group) {
            $effectiveRoutes = ($nodeRoutes.GetEnumerator() | Where-Object Key -ne $machine.Name).Value
            Invoke-LabCommand -UseLocalCredential -ActivityName 'Configuring Node Routes' -NoDisplay -ComputerName $machine -Variable (Get-Variable effectiveRoutes) -ScriptBlock {
                Invoke-Expression $effectiveRoutes
            }
        }

        Invoke-LabCommand -UseLocalCredential -ActivityName 'Configuring systemd units and waiting for Kubelet to become active' -ComputerName $cluster.Group -NoDisplay -Variable $variables -ScriptBlock {
            # CRI
            $service = $systemdTemplates.cri
            $serviceName = try { [regex]::Matches($service, '#daemonname:(.*)').Groups[1].Value } catch { 'containerd' }
            $systemdTemplates.cri | Set-Content -Path "/etc/systemd/system/$($serviceName).service"

            # Kubelet
            $kubeConfigs.Kubelet | Set-Content -Path /var/lib/kubelet/kubelet-config.yaml
            $systemdTemplates.Kubelet | Set-Content -Path /etc/systemd/system/kubelet.service

            # Kube Proxy
            $kubeConfigs.KubeProxy | Set-Content -Path /var/lib/kube-proxy/kube-proxy-config.yaml
            $systemdTemplates.KubeProxy | Set-Content -Path /etc/systemd/system/kube-proxy.service


            # Kube Config
            kubectl config set-cluster $clusterName --certificate-authority=/var/lib/kubelet/ca.crt --embed-certs=true --server=https://$($first.FQDN):6443 --kubeconfig=/var/lib/kubelet/kubeconfig
            kubectl config set-credentials system:node:$(hostname) --client-certificate=/var/lib/kubelet/kubelet.crt --client-key=/var/lib/kubelet/kubelet.key --embed-certs=true --kubeconfig=/var/lib/kubelet/kubeconfig
            kubectl config set-context default --cluster=$clusterName --user=system:node:$(hostname) --kubeconfig=/var/lib/kubelet/kubeconfig
            kubectl config use-context default --kubeconfig=/var/lib/kubelet/kubeconfig

            kubectl config set-cluster $clusterName --certificate-authority=/var/lib/kubelet/ca.crt --embed-certs=true --server=https://$($first.FQDN):6443 --kubeconfig=/var/lib/kube-proxy/kubeconfig
            kubectl config set-credentials system:kube-proxy --client-certificate=/var/lib/kubelet/kube-proxy.crt --client-key=/var/lib/kubelet/kube-proxy.key --embed-certs=true --kubeconfig=/var/lib/kube-proxy/kubeconfig
            kubectl config set-context default --cluster=$clusterName --user=system:kube-proxy --kubeconfig=/var/lib/kube-proxy/kubeconfig
            kubectl config use-context default --kubeconfig=/var/lib/kube-proxy/kubeconfig

            # Daemons
            $null = systemctl daemon-reload 2>&1
            $null = systemctl enable $serviceName kubelet kube-proxy 2>&1
            $null = systemctl start $serviceName kubelet kube-proxy 2>&1

            $timeout = (Get-Date).AddMinutes(5)
            $kubeletStatus = systemctl is-active kubelet
            while ($kubeletStatus -ne "active" -and (Get-Date) -le $timeout) {
                Start-Sleep -Seconds 10
                $kubeletStatus = systemctl is-active kubelet
            }
        }
    }
}
