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

    Invoke-LabCommand -Variable (Get-Variable command) -PassThru -NoDisplay -ComputerName $ComputerName -ScriptBlock {
        # We need to pass cmdline args differently
        $psi = [System.Diagnostics.ProcessStartInfo]::new()
        $psi.Arguments = "$command --kubeconfig=$HOME/admin.kubeconfig"
        $psi.FileName = 'kubectl'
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
    } -UseLocalCredential
}
