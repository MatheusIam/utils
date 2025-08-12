<#
.SYNOPSIS
    Gerencia as configurações de rede de uma interface de forma interativa.
.DESCRIPTION
    Este script, que deve ser executado como Administrador, apresenta um menu para
    que o usuário possa selecionar uma interface de rede e, em seguida, escolher
    entre visualizar suas configurações, aplicar uma configuração estática a partir
    de um arquivo JSON ou redefinir a interface para usar DHCP.
.EXAMPLE
    .\Manage-NetworkConfig.ps1
    (O script verificará os privilégios de administrador e iniciará o modo interativo)
#>

# --- VERIFICAÇÃO DE PRIVILÉGIOS DE ADMINISTRADOR ---
if (-NOT ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Warning "Este script precisa ser executado com privilégios de Administrador."
    Write-Warning "Por favor, abra um novo PowerShell 'Como Administrador' e tente novamente."
    if ($Host.Name -eq "ConsoleHost") {
        Read-Host "Pressione Enter para sair."
    }
    Exit
}

# Ativa o tratamento de erros rigoroso após a verificação de admin
$ErrorActionPreference = 'Stop'

# --- FUNÇÕES AUXILIARES ---

# Função para selecionar um adaptador de rede
function Select-NetworkAdapter {
    Write-Host "A procurar adaptadores de rede..." -ForegroundColor Yellow
    $adapters = Get-NetAdapter

    Write-Host "Por favor, escolha um adaptador de rede da lista abaixo:" -ForegroundColor Cyan
    for ($i = 0; $i -lt $adapters.Count; $i++) {
        $status = if ($adapters[$i].Status -eq 'Up') { "$([char]0x2713)" } else { "$([char]0x2717)" } # Checkmark or X
        Write-Host ("[{0}] {1} ({2}) - Status: {3} {4}" -f ($i + 1), $adapters[$i].Name, $adapters[$i].InterfaceDescription, $adapters[$i].Status, $status)
    }

    $choice = 0
    while ($choice -lt 1 -or $choice -gt $adapters.Count) {
        try {
            $input = Read-Host "Digite o número do adaptador que deseja gerenciar"
            $choice = [int]$input
            if ($choice -lt 1 -or $choice -gt $adapters.Count) { Write-Warning "Seleção inválida." }
        }
        catch { Write-Warning "Entrada inválida. Por favor, insira um número." }
    }
    return $adapters[$choice - 1]
}

# Função para exibir a configuração atual
function Show-CurrentConfiguration($adapter) {
    Write-Host "`n--- Configuração Atual de: $($adapter.Name) ---" -ForegroundColor Yellow
    Get-NetIPConfiguration -InterfaceIndex $adapter.InterfaceIndex | Format-List -Property InterfaceAlias, IPv4Address, IPv4DefaultGateway, DNSServer
    Write-Host "-------------------------------------------------" -ForegroundColor Yellow
}

# Função para aplicar configuração de um JSON
function Set-ConfigurationFromJSON($adapter) {
    $filePath = Read-Host "Digite o caminho completo para o arquivo de configuração JSON"
    if (-not (Test-Path $filePath)) {
        throw "Arquivo não encontrado: $filePath"
    }

    Write-Host "A ler arquivo de configuração: $filePath"
    $config = Get-Content -Raw -Path $filePath | ConvertFrom-Json

    # Validação de consistência
    if ($adapter.InterfaceDescription -ne $config.InterfaceDescription) {
        $confirm = Read-Host "AVISO: O adaptador selecionado ($($adapter.InterfaceDescription)) é diferente do que está no arquivo ($($config.InterfaceDescription)). Deseja continuar? (s/n)"
        if ($confirm -ne 's') {
            Write-Host "Operação cancelada."
            return
        }
    }

    Write-Host "A aplicar configurações de rede..." -ForegroundColor Cyan

    # Limpa IPs antigos e define o novo
    $adapter | Set-NetIPInterface -Dhcp Disabled
    Get-NetIPAddress -InterfaceIndex $adapter.InterfaceIndex -AddressFamily IPv4 | Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue
    New-NetIPAddress -InterfaceIndex $adapter.InterfaceIndex -IPAddress $config.IPAddress -PrefixLength $config.SubnetPrefixLength -DefaultGateway $config.DefaultGateway

    # Aplica DNS
    Set-DnsClientServerAddress -InterfaceIndex $adapter.InterfaceIndex -ServerAddresses $config.DnsServers

    Write-Host "Configuração de rede restaurada com sucesso!" -ForegroundColor Green
}

# Função para resetar para DHCP
function Reset-ToDHCP($adapter) {
    Write-Host "A resetar configurações para DHCP..." -ForegroundColor Cyan

    # Remove rotas estáticas e IPs
    Remove-NetRoute -InterfaceIndex $adapter.InterfaceIndex -DestinationPrefix "0.0.0.0/0" -Confirm:$false -ErrorAction SilentlyContinue
    Get-NetIPAddress -InterfaceIndex $adapter.InterfaceIndex -AddressFamily IPv4 | Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue

    # Habilita DHCP para IP e DNS
    $adapter | Set-NetIPInterface -Dhcp Enabled
    Set-DnsClientServerAddress -InterfaceIndex $adapter.InterfaceIndex -ResetServerAddresses

    Write-Host "Adaptador resetado para obter IP e DNS via DHCP!" -ForegroundColor Green
}


# --- INÍCIO DO SCRIPT ---
try {
    $selectedAdapter = Select-NetworkAdapter

    # Loop do menu principal
    while ($true) {
        Write-Host "`n--- Menu de Gerenciamento para: $($selectedAdapter.Name) ---" -ForegroundColor Yellow
        Write-Host "1. Ver configuração de rede atual"
        Write-Host "2. Aplicar configuração de um arquivo JSON"
        Write-Host "3. Resetar para DHCP (IP e DNS automáticos)"
        Write-Host "4. Selecionar outro adaptador"
        Write-Host "Q. Sair"

        $menuChoice = Read-Host "Escolha uma opção"

        switch ($menuChoice) {
            '1' { Show-CurrentConfiguration $selectedAdapter }
            '2' { Set-ConfigurationFromJSON $selectedAdapter }
            '3' { Reset-ToDHCP $selectedAdapter }
            '4' { $selectedAdapter = Select-NetworkAdapter }
            'q' { Write-Host "A sair..."; break }
            default { Write-Warning "Opção inválida. Tente novamente." }
        }
    }
}
catch {
    Write-Error "Ocorreu uma falha crítica: $_"
}
finally {
    if ($Host.Name -eq 'ConsoleHost') {
        Read-Host "Pressione ENTER para fechar a janela"
    }
}
