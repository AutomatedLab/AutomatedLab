---
external help file: AutomatedLabCore-help.xml
Module Name: AutomatedLabCore
online version: https://automatedlab.org/en/latest/AutomatedLabCore/en-us/Invoke-LabKubectl
schema: 2.0.0
---

# Invoke-LabKubectl

## SYNOPSIS

Invoke kubectl on a Kubernetes cluster or Control Plane node

## SYNTAX

### Cluster (Default)
```
Invoke-LabKubectl -ClusterName <String> -Command <String> [-Local] [<CommonParameters>]
```

### Machine
```
Invoke-LabKubectl -ComputerName <Machine> -Command <String> [-Local] [<CommonParameters>]
```

## DESCRIPTION

Invoke kubectl on a Kubernetes cluster or Control Plane node. Uses the administrative kubeconfig present
in your cluster.

## EXAMPLES

### Example 1
```powershell
PS C:\> Invoke-LabKubectl -Cluster automatedlab -Command "create deployment nginx --image=nginx:latest"
```

Creates an nginx deployment in your cluster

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

### -Command

The command to execute. Do not specify "kubectl", nor "--kubeconfig".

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

### -ComputerName

The lab machine to run kubectl on. Should be a Control Plane node.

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

### -Local

Use local kubectl binary instead of invoking on a control plane node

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

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

### None
## OUTPUTS

### System.Object
## NOTES

## RELATED LINKS

