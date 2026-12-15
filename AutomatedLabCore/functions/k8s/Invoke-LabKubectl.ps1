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
        $Command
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
        Join-Path -Path "$labSources/SoftwarePackages/Kubernetes/$($kubernetesVersion)/" -ChildPath kubectl.exe
    }
    else {
        Join-Path -Path "$labSources/SoftwarePackages/Kubernetes/$($kubernetesVersion)/" -ChildPath kubectl
    }

    $kubeConfig = Join-Path (Get-Lab).LabPath "admin.kubeconfig"

    # We need to pass cmdline args differently
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.Arguments = "$command --kubeconfig=$kubeConfig"
    $psi.FileName = $binaryPath
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true

    $process = [System.Diagnostics.Process]::new()
    $process.StartInfo = $psi
    $null = $process.Start()
    $process.WaitForExit()
    if ($process.ExitCode -ne 0) {
        $process.StandardError.ReadToEnd()
    }
    $process.StandardOutput.ReadToEnd()
}
