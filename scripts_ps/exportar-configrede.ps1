<#
.SYNOPSIS
    Exporta a configuração de rede de uma interface de rede escolhida para um arquivo JSON.
.DESCRIPTION
    Este script guia o usuário de forma interativa para selecionar uma interface de rede
    e escolher um local para salvar suas configurações de rede atuais (IPv4) em um
    arquivo JSON formatado.
.EXAMPLE
    .\exportar-configrede.ps1
    (O script iniciará o modo interativo)
#>

# Ativa o tratamento de erros rigoroso
$ErrorActionPreference = 'Stop'

# --- FUNÇÃO PARA SELEÇÃO INTERATIVA DE ADAPTADOR ---
function Select-NetworkAdapter {
    Write-Host "A procurar adaptadores de rede disponíveis..." -ForegroundColor Yellow
    $adapters = Get-NetAdapter | Where-Object { $_.Status -eq 'Up' }

    if (-not $adapters) {
        Write-Warning "Nenhum adaptador de rede ativo foi encontrado."
        return $null
    }

    Write-Host "Por favor, escolha um adaptador de rede da lista abaixo:" -ForegroundColor Cyan
    for ($i = 0; $i -lt $adapters.Count; $i++) {
        Write-Host ("[{0}] {1} ({2})" -f ($i + 1), $adapters[$i].Name, $adapters[$i].InterfaceDescription)
    }

    $choice = 0
    while ($choice -lt 1 -or $choice -gt $adapters.Count) {
        try {
            $input = Read-Host "Digite o número do adaptador"
            $choice = [int]$input
            if ($choice -lt 1 -or $choice -gt $adapters.Count) {
                Write-Warning "Seleção inválida. Por favor, tente novamente."
            }
        }
        catch {
            Write-Warning "Entrada inválida. Por favor, insira um número."
        }
    }
    return $adapters[$choice - 1]
}

# --- INÍCIO DO SCRIPT ---
try {
    $selectedAdapter = Select-NetworkAdapter
    if (-not $selectedAdapter) {
        throw "Nenhum adaptador selecionado. O script será encerrado."
    }

    Write-Host "Adaptador selecionado: $($selectedAdapter.Name)" -ForegroundColor Green

    $ipConfig = Get-NetIPConfiguration -InterfaceIndex $selectedAdapter.InterfaceIndex
    $ipv4AddressInfo = $ipConfig.IPv4Address | Select-Object -First 1

    if (-not $ipv4AddressInfo) {
        throw "O adaptador '$($selectedAdapter.Name)' não possui um endereço IPv4 configurado."
    }

    # --- Coleta de dados ---
    $networkSettings = [PSCustomObject]@{
        ProfileName          = "ConfigExportada-" + $selectedAdapter.Name.Replace(" ", "_")
        ExportDate           = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
        InterfaceAlias       = $ipConfig.InterfaceAlias
        InterfaceDescription = $selectedAdapter.InterfaceDescription
        MACAddress           = $selectedAdapter.MacAddress
        IPAddress            = $ipv4AddressInfo.IPAddress
        SubnetPrefixLength   = $ipv4AddressInfo.PrefixLength
        DefaultGateway       = ($ipConfig.IPv4DefaultGateway).NextHop
        DnsServers           = $ipConfig.DNSServer.ServerAddresses | Where-Object { $_ -and $_ -notlike "*:*" }
    }

    # --- Seleção do local para salvar ---
    $desktopPath = [Environment]::GetFolderPath('Desktop')
    $defaultFileName = "config-rede-$($selectedAdapter.Name.Replace(' ', '_'))-$(Get-Date -Format 'yyyyMMdd').json"
    $defaultFullPath = Join-Path -Path $desktopPath -ChildPath $defaultFileName

    Write-Host "Onde você gostaria de salvar o arquivo de configuração?" -ForegroundColor Cyan
    $savePath = Read-Host "Pressione ENTER para salvar como '$defaultFullPath' ou digite um caminho completo"

    if ([string]::IsNullOrWhiteSpace($savePath)) {
        $savePath = $defaultFullPath
    }

    # --- Exportação ---
    Write-Host "A exportar configurações para: $savePath" -ForegroundColor Yellow
    $networkSettings | ConvertTo-Json -Depth 5 | Out-File -FilePath $savePath -Encoding UTF8

    Write-Host "Sucesso! As configurações de rede foram salvas em '$savePath'." -ForegroundColor Green

}
catch {
    Write-Error "Ocorreu uma falha: $_"
}
finally {
    # Pausa para o usuário ler a saída em caso de execução direta
    if ($Host.Name -eq 'ConsoleHost') {
        Read-Host "Pressione ENTER para sair"
    }
}
