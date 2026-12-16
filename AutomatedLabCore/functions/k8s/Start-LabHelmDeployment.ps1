function Start-LabHelmDeployment {
    [CmdletBinding(DefaultParameterSetName = 'Cluster')]
    param (
        [Parameter(ParameterSetName = 'Machine', Mandatory = $true)]
        [AutomatedLab.Machine]
        $ComputerName,

        [Parameter(ParameterSetName = 'Cluster', Mandatory = $true)]
        [string]
        $ClusterName,

        [Parameter(ParameterSetName = 'Machine', Mandatory = $true)]
        [Parameter(ParameterSetName = 'Cluster', Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Name,

        [Parameter(ParameterSetName = 'Machine', Mandatory = $true)]
        [Parameter(ParameterSetName = 'Cluster', Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$HelmRepoUri,

        [Parameter(ParameterSetName = 'Machine', Mandatory = $true)]
        [Parameter(ParameterSetName = 'Cluster', Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$HelmRepoName,

        [Parameter(ParameterSetName = 'Machine', Mandatory = $true)]
        [Parameter(ParameterSetName = 'Cluster', Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$HelmChartName,

        [Parameter(ParameterSetName = 'Machine', Mandatory = $false)]
        [Parameter(ParameterSetName = 'Cluster', Mandatory = $false)]
        [ValidateNotNullOrEmpty()]
        [string]$Namespace = 'default',

        [Parameter(ParameterSetName = 'Machine', Mandatory = $false)]
        [Parameter(ParameterSetName = 'Cluster', Mandatory = $false)]
        [string]$ValuesAsString,

        [Parameter(ParameterSetName = 'Machine', Mandatory = $false)]
        [Parameter(ParameterSetName = 'Cluster', Mandatory = $false)]
        [switch]$Local
    )

    if (-not (Get-Lab -ErrorAction SilentlyContinue)) {
        Write-ScreenInfo -Type Error -Message 'No lab imported. Please import one first.'
        return
    }

    if ($ComputerName) {
        $nodeProps = ($ComputerName.Roles | Where-Object Name -eq 'Kubernetes').Properties
        $nodeRole = $nodeProps['NodeRole']
        if ($nodeRole -ne 'ControlPlane') {
            $ComputerName = Get-LabVM -IncludeLinux -Role Kubernetes | Where-Object {
                $props = ($_.Roles | Where-Object Name -eq 'Kubernetes').Properties
                $props['NodeRole'] -eq 'ControlPlane' -and $props['ClusterName'] -eq $nodeRole
            } | Select-Object -First 1
        }
    }

    if ($ClusterName) {
        $ComputerName = Get-LabVM -IncludeLinux -Role Kubernetes | Where-Object {
            $props = ($_.Roles | Where-Object Name -eq 'Kubernetes').Properties
            $props['NodeRole'] -eq 'ControlPlane' -and $props['ClusterName'] -eq $ClusterName
        } | Select-Object -First 1
    }

    $kubernetesVersion = ($ComputerName.Roles | Where-Object Name -eq 'Kubernetes').Properties["Version"]

    $binaryPath = if ($IsWindows -or $PSVersionTable.PSVersion.Major -le 5) {
        Join-Path -Path "$(Get-LabSourcesLocation -Local)/SoftwarePackages/Kubernetes/$($kubernetesVersion)/helmwin/windows-amd64" -ChildPath helm.exe
    }
    else {
        Join-Path -Path "$(Get-LabSourcesLocation -Local)/SoftwarePackages/Kubernetes/$($kubernetesVersion)/helm/linux-amd64" -ChildPath helm
    }

    $kubeConfig = Join-Path (Get-Lab).LabPath "admin.kubeconfig"

    $configScript = {
        $psi = [System.Diagnostics.ProcessStartInfo]::new()
        $psi.Arguments = "repo add $HelmRepoName $HelmRepoUri --kubeconfig=$kubeConfig"
        $psi.FileName = $binaryPath
        $psi.WorkingDirectory = Split-Path $binaryPath
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $false

        $process = [System.Diagnostics.Process]::new()
        $process.StartInfo = $psi
        $null = $process.Start()
        $process.StandardOutput.ReadToEnd()
        $process.WaitForExit()

        $psi = [System.Diagnostics.ProcessStartInfo]::new()
        $psi.Arguments = "repo update"
        $psi.FileName = $binaryPath
        $psi.WorkingDirectory = Split-Path $binaryPath
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $false

        $process = [System.Diagnostics.Process]::new()
        $process.StartInfo = $psi
        $null = $process.Start()
        $process.StandardOutput.ReadToEnd()
        $process.WaitForExit()

        $psi = [System.Diagnostics.ProcessStartInfo]::new()
        $psi.Arguments = "upgrade -i $Name $HelmRepoName/$HelmChartName --namespace $Namespace --create-namespace $ValuesAsString --kubeconfig=$kubeConfig"
        $psi.FileName = $binaryPath
        $psi.WorkingDirectory = Split-Path $binaryPath
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $false

        $process = [System.Diagnostics.Process]::new()
        $process.StartInfo = $psi
        $null = $process.Start()
        $process.StandardOutput.ReadToEnd()
        $process.WaitForExit()
    }

    if ((Get-Lab).DefaultVirtualizationEngine -eq 'Azure' -or -not $Local.IsPresent) {
        Invoke-LabCommand -ComputerName $ComputerName -ScriptBlock {
            $kubeConfig = "$HOME/admin.kubeconfig"
            $binaryPath = "helm"
        } -NoDisplay

        Invoke-LabCommand -ComputerName $ComputerName -ScriptBlock $configScript -Variable (Get-Variable HelmRepoName, HelmRepoUri, HelmChartName, Namespace, ValuesAsString, Name) -PassThru -NoDisplay
        return
    }

    $configScript.Invoke()
}
