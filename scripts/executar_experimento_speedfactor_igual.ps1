param(
    [int[]]$Seeds = (1000..1029),
    [int[]]$Fluxos = @(300, 450, 625),
    [switch]$Teste
)

$ErrorActionPreference = "Stop"
Set-Location (Split-Path $PSScriptRoot -Parent)
$origemOficial = ".\output\experimento_final\baseline_v1"
$PastaSaida = ".\output\experimentos_exploratorios\speedfactor_igual_v1"
if ($Teste) { $Seeds = @(1000); $PastaSaida += "_teste" }
if (-not (Test-Path $origemOficial -PathType Container)) { throw "Coleta oficial local ausente: $origemOficial" }

# ------------------------------------------------------------
# Cronometragem da coleta oficial
# ------------------------------------------------------------

$inicioExperimento = Get-Date
$cronometroExperimento = [System.Diagnostics.Stopwatch]::StartNew()

# ============================================================
# EXPERIMENTO EXPLORATORIO - SPEEDFACTOR COMUM
#
# Objetivo deste script:
# - executar as simulacoes oficiais;
# - preservar as saidas brutas;
# - NAO realizar analise estatistica;
# - NAO alterar rede, demanda ou perfis durante a coleta.
#
# Seeds oficiais padrao: 1000..1029 (30 repeticoes).
# O numero 1000 e apenas uma convencao organizacional.
# ============================================================

$rede = ".\config\nereu_ramos.net.xml"
$configDemanda = ".\config\demanda\demanda_v2.json"
$perfis = ".\config\perfis\perfis_speedfactor_igual.add.xml"

$scriptDemanda = ".\scripts\gerar_demanda_v2.py"
$scriptPerfis = ".\scripts\atribuir_perfis.py"

$inicioDemanda = 0
$fimDemanda = 600
$fimSimulacao = 1800
$passo = 0.1
$timeToImpatience = 45

$cenarios = @(
    "REF",
    "EQU",
    "CAU",
    "AGR",
    "MIX_C",
    "MIX_N",
    "MIX_A"
)

# Verifica a configuracao congelada e todos os arquivos de entrada antes de iniciar.
$origSnapshot = Join-Path $origemOficial "_config_snapshot"
foreach ($par in @(
    @($rede, "nereu_ramos.net.xml"),
    @($configDemanda, "demanda_v2.json"),
    @($scriptDemanda, "gerar_demanda_v2.py"),
    @($scriptPerfis, "atribuir_perfis.py"),
    @(".\config\perfis\perfis_final.add.xml", "perfis_final.add.xml")
)) {
    if ((Get-FileHash $par[0]).Hash -ne (Get-FileHash (Join-Path $origSnapshot $par[1])).Hash) {
        throw "Configuracao atual diverge do snapshot oficial: $($par[0])"
    }
}
# Compara a estrutura e os atributos, sem depender de BOM, CRLF ou comentarios.
[xml]$original = Get-Content -LiteralPath ".\config\perfis\perfis_final.add.xml" -Raw
[xml]$variante = Get-Content -LiteralPath $perfis -Raw
$origTypes = $original.SelectNodes("/additional/vType")
$novoTypes = $variante.SelectNodes("/additional/vType")
if ($original.DocumentElement.Name -cne "additional" -or $variante.DocumentElement.Name -cne "additional" -or
    $origTypes.Count -ne 3 -or $novoTypes.Count -ne 3 -or
    $original.SelectNodes("/additional/*").Count -ne 3 -or
    $variante.SelectNodes("/additional/*").Count -ne 3 -or
    $original.DocumentElement.Attributes.Count -ne 0 -or $variante.DocumentElement.Attributes.Count -ne 0) {
    throw "Estrutura dos XMLs de perfis inesperada"
}
for ($i = 0; $i -lt $origTypes.Count; $i++) {
    $a = $origTypes.Item($i)
    $b = $novoTypes.Item($i)
    $id = $a.GetAttribute("id")
    if ($id -cne $b.GetAttribute("id") -or $a.Attributes.Count -ne $b.Attributes.Count -or
        $a.SelectNodes("*").Count -ne 0 -or $b.SelectNodes("*").Count -ne 0 -or
        -not [string]::IsNullOrWhiteSpace($a.InnerText) -or -not [string]::IsNullOrWhiteSpace($b.InnerText)) {
        throw "Estrutura do perfil diverge: $id"
    }
    foreach ($attr in $a.Attributes) {
        $valor = $attr.Value
        if ($attr.Name -ceq "speedFactor") { $valor = "1.00" }
        if (-not $b.HasAttribute($attr.Name) -or $b.GetAttribute($attr.Name) -cne $valor) {
            throw "Atributo inesperado no perfil ${id}: $($attr.Name)"
        }
    }
    if ($b.GetAttribute("speedFactor") -cne "1.00") {
        throw "speedFactor incorreto no perfil $id"
    }
}
Write-Host "Perfis verificados: somente speedFactor foi igualado."
$versao = (sumo --version | Out-String)
if ($LASTEXITCODE -ne 0 -or $versao -notmatch 'Eclipse SUMO sumo 1\.27\.1\b') { throw "Use SUMO 1.27.1, como na coleta oficial" }
foreach ($s in $Seeds) {
    foreach ($f in $Fluxos) {
        $bloco = Join-Path $origemOficial "seed_$s\fluxo_$f"
        foreach ($nome in @("demanda\base.trips.xml", "demanda\base.rou.xml")) {
            if (-not (Test-Path (Join-Path $bloco $nome) -PathType Leaf)) { throw "Entrada ausente: $bloco\$nome" }
        }
        foreach ($c in $cenarios) {
            if (-not (Test-Path (Join-Path $bloco "$c\rotas.rou.xml") -PathType Leaf)) { throw "Rota ausente: $bloco\$c" }
        }
    }
}

$arquivosObrigatorios = @(
    $rede,
    $configDemanda,
    $perfis,
    $scriptDemanda,
    $scriptPerfis
)

foreach ($arquivo in $arquivosObrigatorios) {
    if (-not (Test-Path $arquivo)) {
        throw "Arquivo obrigatorio nao encontrado: $arquivo"
    }
}

# ------------------------------------------------------------
# Protecao contra sobrescrita acidental
# ------------------------------------------------------------

if (Test-Path $PastaSaida) {
    throw "Pasta exploratoria ja existe; preserve ou renomeie manualmente: $PastaSaida"
}

New-Item -ItemType Directory -Force $PastaSaida | Out-Null

# Pasta temporaria apenas para a saida intermediaria do gerador V2.
# Nao regenerar demanda: copiar arquivos oficiais, sem alterar a origem.

# ------------------------------------------------------------
# Snapshot da configuracao e manifesto de reproducibilidade
# ------------------------------------------------------------

$pastaSnapshot = Join-Path $PastaSaida "_config_snapshot"
New-Item -ItemType Directory -Force $pastaSnapshot | Out-Null

Copy-Item $rede (Join-Path $pastaSnapshot "nereu_ramos.net.xml") -Force
Copy-Item $configDemanda (Join-Path $pastaSnapshot "demanda_v2.json") -Force
Copy-Item $perfis (Join-Path $pastaSnapshot "perfis_final.add.xml") -Force
Copy-Item $scriptDemanda (Join-Path $pastaSnapshot "gerar_demanda_v2.py") -Force
Copy-Item $scriptPerfis (Join-Path $pastaSnapshot "atribuir_perfis.py") -Force

if ($PSCommandPath -and (Test-Path $PSCommandPath)) {
    Copy-Item $PSCommandPath (Join-Path $pastaSnapshot "executar_experimento_speedfactor_igual.ps1") -Force
}

$gitCommit = "indisponivel"
$gitStatus = "indisponivel"
try {
    $gitCommit = (git rev-parse HEAD 2>$null | Out-String).Trim()
    $gitStatus = (git status --porcelain 2>$null | Out-String).Trim()
    if ([string]::IsNullOrWhiteSpace($gitStatus)) {
        $gitStatus = "working tree clean"
    }
} catch {}

$sumoVersion = "indisponivel"
try {
    $sumoVersion = (sumo --version 2>&1 | Out-String).Trim()
} catch {
    throw "Nao foi possivel executar 'sumo --version'. Verifique o PATH do SUMO."
}

$hashRede = (Get-FileHash $rede -Algorithm SHA256).Hash
$hashDemanda = (Get-FileHash $configDemanda -Algorithm SHA256).Hash
$hashPerfis = (Get-FileHash $perfis -Algorithm SHA256).Hash
$hashGerador = (Get-FileHash $scriptDemanda -Algorithm SHA256).Hash
$hashAtribuidor = (Get-FileHash $scriptPerfis -Algorithm SHA256).Hash

$manifesto = @"
EXPERIMENTO EXPLORATORIO - SPEEDFACTOR COMUM
======================

Criado em: $(Get-Date -Format "yyyy-MM-dd HH:mm:ss")

Seeds:
$($Seeds -join ", ")

Fluxos/demandas:
$($Fluxos -join ", ")

Cenarios:
$($cenarios -join ", ")

Demanda:
inicio = $inicioDemanda s
fim = $fimDemanda s

Simulacao:
fim = $fimSimulacao s
step-length = $passo s
time-to-impatience = $timeToImpatience s
time-to-teleport = -1
collision.check-junctions = true
collision.action = warn
tripinfo-output.write-unfinished = true

Perfis:
arquivo = $perfis
speedFactor = 1.00 nos tres perfis
speedDev = 0.10 nos tres perfis
origem_rotas = $origemOficial
carater = exploratorio pos-banca; nao substitui coleta oficial
jmTimegapMinor = 0.80 nos tres perfis
lcStrategic = 1.0 nos tres perfis
lcStrategicLookahead = padrao do SUMO

Git:
commit = $gitCommit
status =
$gitStatus

SHA256:
rede = $hashRede
demanda = $hashDemanda
perfis = $hashPerfis
gerador_demanda = $hashGerador
atribuidor_perfis = $hashAtribuidor

SUMO:
$sumoVersion

OBSERVACAO:
Os numeros das seeds sao identificadores de inicializacao do
gerador pseudoaleatorio. A escolha da faixa 1000..1029 e
organizacional; reutilizada aqui para comparacao pareada com a coleta oficial.
"@

$manifesto | Set-Content (Join-Path $PastaSaida "manifesto.txt") -Encoding UTF8

# Registro simples das execucoes.
$registro = Join-Path $PastaSaida "registro_execucoes.csv"
if (-not (Test-Path $registro)) {
    "seed;fluxo;cenario;inicio;fim;exit_code;status" |
        Set-Content $registro -Encoding UTF8
}

Write-Host ""
Write-Host "================================================================"
Write-Host " EXPERIMENTO EXPLORATORIO - SPEEDFACTOR COMUM"
Write-Host "================================================================"
Write-Host "Seeds:   $($Seeds -join ', ')"
Write-Host "Fluxos:  $($Fluxos -join ', ')"
Write-Host "Cenarios: $($cenarios -join ', ')"
Write-Host "Saida:   $PastaSaida"
Write-Host "Perfis:  $perfis"
Write-Host "Git:     $gitCommit"
Write-Host "================================================================"
Write-Host ""

# ------------------------------------------------------------
# Funcao: gera (ou reutiliza) a demanda-base da seed/fluxo
# ------------------------------------------------------------

function Obter-DemandaBase {
    param(
        [int]$Seed,
        [int]$Fluxo,
        [string]$PastaFluxo
    )

    $pastaDemanda = Join-Path $PastaFluxo "demanda"
    New-Item -ItemType Directory -Force $pastaDemanda | Out-Null

    $tripsBase = Join-Path $pastaDemanda "base.trips.xml"
    $rotasBase = Join-Path $pastaDemanda "base.rou.xml"

    $fonte = Join-Path $origemOficial "seed_$Seed\fluxo_$Fluxo\demanda"
    Copy-Item (Join-Path $fonte "base.trips.xml") $tripsBase
    Copy-Item (Join-Path $fonte "base.rou.xml") $rotasBase

    $quantidade = (Select-String -Path $rotasBase -Pattern "<vehicle ").Count
    if ($quantidade -ne $Fluxo) {
        throw "Seed $Seed / fluxo ${Fluxo}: esperados $Fluxo veiculos, encontrados $quantidade."
    }

    return [string]$rotasBase
}

# ------------------------------------------------------------
# Execucoes
# ------------------------------------------------------------

$totalExecucoes = $Seeds.Count * $Fluxos.Count * $cenarios.Count
$indiceExecucao = 0

foreach ($seed in $Seeds) {
    foreach ($fluxo in $Fluxos) {

        $pastaFluxo = Join-Path $PastaSaida "seed_$seed\fluxo_$fluxo"
        New-Item -ItemType Directory -Force $pastaFluxo | Out-Null

        $rotasBase = Obter-DemandaBase -Seed $seed -Fluxo $fluxo -PastaFluxo $pastaFluxo

        foreach ($cenario in $cenarios) {
            $indiceExecucao++

            $pastaCenario = Join-Path $pastaFluxo $cenario
            $marcadorOK = Join-Path $pastaCenario "EXECUCAO_OK.txt"

            New-Item -ItemType Directory -Force $pastaCenario | Out-Null

            $rotaCenario = Join-Path $pastaCenario "rotas.rou.xml"

            Write-Host ""
            Write-Host "================================================================"
            Write-Host " [$indiceExecucao/$totalExecucoes]"
            Write-Host " seed=$seed | fluxo=$fluxo | cenario=$cenario"
            Write-Host "================================================================"

            # A mesma demanda-base e usada para os sete cenarios.
            # Muda somente a composicao dos tipos comportamentais.
            $fonteRota = Join-Path $origemOficial "seed_$seed\fluxo_$fluxo\$cenario\rotas.rou.xml"
            Copy-Item $fonteRota $rotaCenario
            if ((Get-FileHash $fonteRota).Hash -ne (Get-FileHash $rotaCenario).Hash) { throw "Rota copiada diverge da oficial" }

            $inicioExec = Get-Date

            $tripinfo = Join-Path $pastaCenario "tripinfo.xml"
            $stats = Join-Path $pastaCenario "stats.xml"
            $summary = Join-Path $pastaCenario "summary.xml"
            $queues = Join-Path $pastaCenario "queues.xml"
            $lanechanges = Join-Path $pastaCenario "lanechanges.xml"
            $collisions = Join-Path $pastaCenario "collisions.xml"
            $warnings = Join-Path $pastaCenario "warnings.log"
            $sumolog = Join-Path $pastaCenario "sumo.log"

            sumo `
                -n $rede `
                -r $rotaCenario `
                -a $perfis `
                --begin 0 `
                --end $fimSimulacao `
                --step-length $passo `
                --seed $seed `
                --time-to-impatience $timeToImpatience `
                --time-to-teleport -1 `
                --collision.check-junctions true `
                --collision.action warn `
                --tripinfo-output $tripinfo `
                --tripinfo-output.write-unfinished true `
                --statistic-output $stats `
                --summary-output $summary `
                --summary-output.period 1 `
                --queue-output $queues `
                --queue-output.period 1 `
                --lanechange-output $lanechanges `
                --collision-output $collisions `
                --error-log $warnings `
                --log $sumolog `
                --no-step-log true

            $exitCode = $LASTEXITCODE
            $fimExec = Get-Date

            if ($exitCode -ne 0) {
                "$seed;$fluxo;$cenario;$($inicioExec.ToString('s'));$($fimExec.ToString('s'));$exitCode;ERRO_SUMO" |
                    Add-Content $registro -Encoding UTF8

                throw "SUMO retornou erro: seed $seed / fluxo $fluxo / cenario $cenario."
            }

            # Saidas essenciais para as metricas previstas no PTC.
            $saidasEssenciais = @(
                $tripinfo,
                $stats,
                $summary,
                $queues
            )

            foreach ($saida in $saidasEssenciais) {
                if (-not (Test-Path $saida)) {
                    "$seed;$fluxo;$cenario;$($inicioExec.ToString('s'));$($fimExec.ToString('s'));$exitCode;SAIDA_AUSENTE" |
                        Add-Content $registro -Encoding UTF8

                    throw "Saida essencial ausente: $saida"
                }
            }

            # Metadados da execucao individual.
            @"
seed=$seed
fluxo=$fluxo
cenario=$cenario
inicio=$($inicioExec.ToString("s"))
fim=$($fimExec.ToString("s"))
sim_end=$fimSimulacao
demand_begin=$inicioDemanda
demand_end=$fimDemanda
step_length=$passo
time_to_impatience=$timeToImpatience
jmTimegapMinor=0.80
perfil_file=$perfis
git_commit=$gitCommit
"@ | Set-Content (Join-Path $pastaCenario "execucao.txt") -Encoding UTF8

            "OK - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" |
                Set-Content $marcadorOK -Encoding UTF8

            "$seed;$fluxo;$cenario;$($inicioExec.ToString('s'));$($fimExec.ToString('s'));$exitCode;OK" |
                Add-Content $registro -Encoding UTF8
        }
    }
}

Write-Host ""
Write-Host "================================================================"
Write-Host " COLETA EXPLORATORIA CONCLUIDA"
Write-Host "================================================================"
Write-Host "Pasta: $PastaSaida"
Write-Host "Registro: $registro"
Write-Host "Manifesto: $(Join-Path $PastaSaida 'manifesto.txt')"
Write-Host ""
Write-Host "Este script NAO analisa os resultados."
Write-Host "A analise sera executada posteriormente a partir dos XMLs salvos."
Write-Host "================================================================"

# ------------------------------------------------------------
# Finaliza e registra o tempo total da coleta
# ------------------------------------------------------------

$cronometroExperimento.Stop()
$fimExperimento = Get-Date

$arquivoTempo = Join-Path $PastaSaida "tempo_execucao.txt"

$registroTempo = @"
EXPERIMENTO FINAL - TEMPO DE EXECUCAO
=====================================

Inicio: $($inicioExperimento.ToString("yyyy-MM-dd HH:mm:ss"))
Fim: $($fimExperimento.ToString("yyyy-MM-dd HH:mm:ss"))

Duracao:
$($cronometroExperimento.Elapsed.ToString())

Duracao em minutos:
$([math]::Round($cronometroExperimento.Elapsed.TotalMinutes, 2))

Duracao em horas:
$([math]::Round($cronometroExperimento.Elapsed.TotalHours, 3))

Numero de execucoes previstas:
$($Seeds.Count * $Fluxos.Count * $cenarios.Count)
"@

$registroTempo | Set-Content $arquivoTempo -Encoding UTF8

Write-Host ""
Write-Host "Tempo total da coleta:"
Write-Host "  Inicio:  $($inicioExperimento.ToString('yyyy-MM-dd HH:mm:ss'))"
Write-Host "  Fim:     $($fimExperimento.ToString('yyyy-MM-dd HH:mm:ss'))"
Write-Host "  Duracao: $($cronometroExperimento.Elapsed)"
Write-Host "  Horas:   $([math]::Round($cronometroExperimento.Elapsed.TotalHours, 3))"
Write-Host ""
Write-Host "Tempo salvo em: $arquivoTempo"