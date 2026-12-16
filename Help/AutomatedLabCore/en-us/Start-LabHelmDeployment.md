---
external help file: AutomatedLabCore-help.xml
Module Name: AutomatedLabCore
online version: https://automatedlab.org/en/latest/AutomatedLabCore/en-us/Start-LabHelmDeployment
schema: 2.0.0
---

# Start-LabHelmDeployment

## SYNOPSIS

Starts a Helm Chart deployment

## SYNTAX

### Cluster (Default)
```
Start-LabHelmDeployment -ClusterName <String> -Name <String> -HelmRepoUri <String> -HelmRepoName <String>
 -HelmChartName <String> [-Namespace <String>] [-ValuesAsString <String>] [-Local] [<CommonParameters>]
```

### Machine
```
Start-LabHelmDeployment -ComputerName <Machine> -Name <String> -HelmRepoUri <String> -HelmRepoName <String>
 -HelmChartName <String> [-Namespace <String>] [-ValuesAsString <String>] [-Local] [<CommonParameters>]
```

## DESCRIPTION

Uses a local copy of the helm binary to start a helm upgrade -i for a given repo, chart name and set of values.

## EXAMPLES

### Example 1
```powershell
PS C:\> Start-LabHelmDeployment -Cluster al10bonk8s -HelmRepoUri https://kubernetes-sigs.github.io/nfs-subdir-external-provisioner -HelmRepoName nfs-subdir-external-provisioner -HelmChartName nfs-subdir-external-provisioner -Namespace nfs-provisioner -ValuesAsString '--set nfs.server=1.2.3.4 --set nfs.path=/opt/clusterstorage --set storageClass.name=nfs-subdir --set storageClass.reclaimPolicy=Delete --set storageClass.archiveOnDelete=false'
```

Deploys the helm chart `nfs-subdir-external-provisioner` which is being published in the repo `https://kubernetes-sigs.github.io/nfs-subdir-external-provisioner`. A number of parameters (or Helm values) is configured.

## PARAMETERS

### -ClusterName
Name of the cluster as specified in your lab definition

```yaml
Type: String
Parameter Sets: Cluster
Aliases:

Required: True
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -ComputerName
The lab machine to run kubectl on.
Should be a Control Plane node.

```yaml
Type: Machine
Parameter Sets: Machine
Aliases:

Required: True
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -HelmChartName
Name of the Helm Chart inside the repo

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: True
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -HelmRepoName
Name of the repo

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: True
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -HelmRepoUri
URI of the Helm repo to add

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: True
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Local

Use local Helm binary instead of invoking on a control plane node

```yaml
Type: SwitchParameter
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Name
{{ Fill Name Description }}

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: True
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Namespace
Namespace to deploy in

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -ValuesAsString
Values to set, as a space-limited list like you'd set on a command line

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

### None
## OUTPUTS

### System.Object
## NOTES

## RELATED LINKS

