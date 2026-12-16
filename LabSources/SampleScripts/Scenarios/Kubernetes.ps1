param (
    [ValidateScript({ $_ % 2 -ne 0 })]
    [uint16]
    $ControlPlaneCount = 1,

    [uint16]
    $WorkerCount = 1
)

$labName = 'ALLovesLKubernetes'

New-LabDefinition -Name $labName -DefaultVirtualizationEngine HyperV

Add-LabVirtualNetworkDefinition -Name $labName -AddressSpace 192.168.130.0/24 -UseNat

$PSDefaultParameterValues = @{
    'Add-LabMachineDefinition:Network'         = $labName
    'Add-LabMachineDefinition:ToolsPath'       = "$labSources\Tools"
    'Add-LabMachineDefinition:Memory'          = 8GB
    'Add-LabMachineDefinition:OperatingSystem' = 'Windows Server 2025 Datacenter Evaluation'
    'Add-LabMachineDefinition:DomainName'      = 'contoso.com'
}

Add-LabDomainDefinition -Name contoso.com -AdminUser install -AdminPassword Somepass1
Set-LabInstallationCredential -Username Install -Password Somepass1

Add-LabMachineDefinition -Name LINDC1 -Roles RootDC

# Make sure to download an ISO that contains the selected packages as well as SSSD,oddjob,oddjob-mkhomedir and adcli
# Or use an internet-connected lab so that the packages can be loaded on the fly

# Internet-connected machines required for kubernetes
foreach ($number in 1..$ControlPlaneCount) {
    $cp = Get-LabMachineRoleDefinition -Role Kubernetes -Properties @{
        Version               = "1.37.2"
        ClusterName           = "a10bonk8s"
        NodeRole              = "ControlPlane"
        ServiceClusterIpRange = "10.100.0.0/24"
        ClusterCidr           = "10.200.0.0/16"
    }
    Add-LabMachineDefinition -Name LINCP$number -OperatingSystem 'Fedora 45' -SshPublicKeyPath $HOME\.ssh\id_ed25519.pub -SshPrivateKeyPath $home\.ssh\id_ed25519 -Roles $cp
}

foreach ($number in 1..$WorkerCount) {
    $worker = Get-LabMachineRoleDefinition -Role Kubernetes -Properties @{
        Version     = "1.37.2"
        ClusterName = "a10bonk8s"
        NodeRole    = "Worker"
    }
    Add-LabMachineDefinition -Name LINWN$number -OperatingSystem 'Fedora 45' -SshPublicKeyPath $HOME\.ssh\id_ed25519.pub -SshPrivateKeyPath $home\.ssh\id_ed25519 -Roles $worker
}

Install-Lab

Invoke-LabKubectl -Cluster a10bonk8s -Command 'get nodes'
Invoke-LabKubectl -Cluster a10bonk8s -Command 'get pods -A'
