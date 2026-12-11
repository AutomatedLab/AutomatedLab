# AutomatedLab kubernetes Role
## about_AutomatedLab_kubernetes

# SHORT DESCRIPTION
Generic help about the Role 'kubernetes' in AutomatedLab

# LONG DESCRIPTION

## Kubernetes

The Kubernetes role enables you to - you guessed it - deploy one or more Kubernetes clusters in your lab. In its initial
implementation, AutomatedLab uses containerd as its CRI, NFS for cluster storage, and bridge networking for cluster networking.

You only need to specify the node role, but you can of course configure node and pod networks, as well as the cluster name.

AutomatedLab does not do anything special, so the Kubernetes docs apply. Do read them. Most notably: You need an uneven
number of control plane nodes. This is validated, in case your forget.

### Adding nodes

In the following example, you can see one control plane and two workers being added.

```powershell
$cp = Get-LabMachineRoleDefinition -Role Kubernetes -Properties @{
    Version               = "1.37.2"
    ClusterName           = "a10bonk8s"
    NodeRole              = "ControlPlane" # Mandatory
    ServiceClusterIpRange = "10.100.0.0/24"
    ClusterCidr           = "10.200.0.0/16"
}
Add-LabMachineDefinition -Name LINCP1 -OperatingSystem 'Fedora 45' -SshPublicKeyPath $HOME\.ssh\id_ed25519.pub -SshPrivateKeyPath $home\.ssh/id_ed25519 -Roles $cp

$worker = Get-LabMachineRoleDefinition -Role Kubernetes -Properties @{
    Version               = "1.37.2"
    ClusterName           = "a10bonk8s"
    NodeRole              = "Worker" # Mandatory
}
Add-LabMachineDefinition -Name LINWN1 -OperatingSystem 'Fedora 45' -SshPublicKeyPath $HOME\.ssh\id_ed25519.pub -SshPrivateKeyPath $home\.ssh/id_ed25519 -Roles $worker
Add-LabMachineDefinition -Name LINWN2 -OperatingSystem 'Fedora 45' -SshPublicKeyPath $HOME\.ssh\id_ed25519.pub -SshPrivateKeyPath $home\.ssh/id_ed25519 -Roles $worker
```

### Expert users only - Overriding installation snippets

To be able to deploy different CRI, CSI, and CNI, AutomatedLab exposes a bunch of hidden config settings:

- KubernetesKubeConfigs contains YAML-Configs for Kube Proxy (KubeProxy), Scheduler (KubeScheduler), and Kubelet (Kubelet)
- KubernetesSystemdTemplates contains systemd units for CRI, etcd, API server, Controller Manager, Proxy, Scheduler, and Kubelet.
- KubernetesCsiSnippet contains the config code for CSI. Valid variables to use: `$clusterName, $clusterCidr, $serviceClusterIpRange, $nodeSubnet`
- KubernetesCniSnippet contains the config code for CNI. Valid variables to use: `$clusterName, $clusterCidr, $serviceClusterIpRange, $nodeSubnet`
- KubernetesCriSnippet contains the config code for CRI. Valid variables to use: `$clusterName, $clusterCidr, $serviceClusterIpRange, $nodeSubnet`
- KubernetesVersionedComponentUrls, Versioned URLs for etcd, cri, cni, csi. Valid Replacements are `KUBEVERSION`, replaced with e.g. 1.37.5, and `KUBEVERSIONMAJORMINOR`, replaced with e.g. 1.37. Valid variables in PostScript are $theFile containing the result of Get-LabInternetfile and $destination containing the extracted archive folder.
- KubernetesComponentUrls, Kubernetes Components. No reason to change this. Valid Replacements are `KUBEVERSION`, replaced with e.g. 1.37.5, and `KUBEVERSIONMAJORMINOR`, replaced with e.g. 1.37

Take great care when updating the map of Kube configs and SystemD templates, and register an updated map containing all keys.
