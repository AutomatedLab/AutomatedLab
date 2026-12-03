function Get-LabAzureAvailableSku {
    [CmdletBinding(DefaultParameterSetName = 'DisplayName')]
    param
    (
        [Parameter(Mandatory, ParameterSetName = 'DisplayName')]
        [Alias('Location')]
        [string]
        $DisplayName,

        [Parameter(Mandatory, ParameterSetName = 'Name')]
        [string]
        $LocationName
    )

    Test-LabHostConnected -Throw -Quiet

    function Get-Skus {
        param(
            [array]
            $Publishers,

            [string]
            $PublisherName
        )
        
        # For each publisher, get latest image AND REQUEST THAT SPECIFIC IMAGE to be able to see the Hyper-V generation. Marvelous.
        $publishers |
        Where-Object PublisherName -eq $PublisherName |
        Get-AzVMImageOffer |
        Get-AzVMImageSku |
        Get-AzVMImage |
        Group-Object -Property Skus, Offer |
        ForEach-Object { $_.Group | Sort-Object -Property { $_.Version -as [Version] } -Descending | Select-Object -First 1 | Get-AzVmImage } |
        Where-Object { $_.PurchasePlan -eq $null -and $_.ImageDeprecationStatus.ImageState -eq 'Active' } |
        ForEach-Object {
            [AutomatedLab.Azure.AzureOSImage]@{
                Id               = $_.Id
                HyperVGeneration = $_.HyperVGeneration
                Location         = $_.Location
                Offer            = $_.Offer
                PublisherName    = $_.PublisherName
                Skus             = $_.Skus
                Version          = $_.Version
            }
        }
    }

    $azLocation = Get-AzLocation | Where-Object { $_.DisplayName -eq $DisplayName -or $_.Location -eq $LocationName }
    if (-not $azLocation) {
        Write-ScreenInfo -Type Error -Message "No location found matching DisplayName '$DisplayName' or Name '$LocationName'"
    }
    $publishers = Get-AzVMImagePublisher -Location $azLocation.Location
    
    # Server
    Get-Skus -Publishers $publishers -PublisherName 'MicrosoftWindowsServer'

    # Linux
    # Ubuntu - official
    Get-Skus -Publishers $publishers -PublisherName 'Canonical'

    # RedHat - official
    Get-Skus -Publishers $publishers -PublisherName 'RedHat' | Where-Object Skus -notmatch '(RAW|LVM|CI)'

    # CentOS
    Get-Skus -Publishers $publishers -PublisherName 'OpenLogic'

    # Kali
    Get-Skus -Publishers $publishers -PublisherName 'Kali-Linux'

    # Desktop
    Get-Skus -Publishers $publishers -PublisherName 'MicrosoftWindowsDesktop'

    # SQL
    Get-Skus -Publishers $publishers -PublisherName 'MicrosoftSQLServer'

    # VisualStudio
    Get-Skus -Publishers $publishers -PublisherName 'MicrosoftVisualStudio'

    # Client OS
    Get-Skus -Publishers $publishers -PublisherName 'MicrosoftVisualStudio'

    # Sharepoint 2013 and 2016
    Get-Skus -Publishers $publishers -PublisherName 'MicrosoftSharePoint' | Where-Object Offer -eq 'MicrosoftSharePointServer'
}
