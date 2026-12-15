function Invoke-LabKubectl {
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
        [string]
        $Command,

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
        Join-Path -Path "$(Get-LabSourcesLocation -Local)/SoftwarePackages/Kubernetes/$($kubernetesVersion)/" -ChildPath kubectl.exe
    }
    else {
        Join-Path -Path "$(Get-LabSourcesLocation -Local)/SoftwarePackages/Kubernetes/$($kubernetesVersion)/" -ChildPath kubectl
    }

    $kubeConfig = Join-Path (Get-Lab).LabPath "admin.kubeconfig"

    # We need to pass cmdline args differently
    $configScript = {
        $psi = [System.Diagnostics.ProcessStartInfo]::new()
        $psi.Arguments = "$Command --kubeconfig=$kubeConfig"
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
            $binaryPath = "kubectl"
        } -NoDisplay

        Invoke-LabCommand -ComputerName $ComputerName -ScriptBlock $configScript -NoDisplay -PassThru -Variable (Get-Variable Command)
        return
    }

    $configScript.Invoke()
}
