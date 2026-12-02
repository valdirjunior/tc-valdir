# Experimento complementar pós-banca — speedFactor uniforme

**Data:** 02/12/2026. **Natureza:** exploração independente após o encerramento da revisão do TC. Não integra nem substitui a versão final entregue.

## Objetivo e delineamento

Investigar a sugestão da banca de igualar a velocidade desejada nominal dos perfis. Foram alterados exclusivamente os valores de speedFactor do cauteloso (0,90 → 1,00) e do agressivo (1,10 → 1,00); o normal permaneceu em 1,00 e speedDev em 0,10 nos três perfis. Assim, a distribuição nominal é comum, mas as velocidades efetivas não são necessariamente iguais. Os demais parâmetros, rede, rotas, atribuições individuais, demandas, sementes e opções do SUMO 1.27.1 foram preservados. Foram realizadas 630 execuções (30 sementes × 3 demandas × 7 composições), em 35 min 26 s. A comparação é pareada por semente, demanda e composição.

O analisador experimental (commit 3ccd1f9) reutilizou o consolidador oficial para as 629 execuções completas e tratou explicitamente a execução inacabada. Os 1.350 controles de REF (90 execuções × 15 indicadores) coincidiram dentro da tolerância numérica. A base oficial utilizada possui SHA256 6494e415f8e37cdbe06c1c68dd7fef6c08f6c52773e461441ffe07b935cd0701. Os resultados abaixo foram conferidos nos CSVs produzidos localmente.

## Contrastes de tempo médio de viagem

Diferença composição − REF, em segundos (média ± desvio-padrão amostral dos contrastes entre sementes). Valores negativos representam menor tempo de viagem.

| Demanda | Composição | Original | Uniforme | Pares |
|---:|---|---:|---:|---:|
| 300 | EQU | +1,20 ± 0,52 | −0,17 ± 0,32 | 30 |
| 300 | CAU | +6,15 ± 0,48 | +0,31 ± 0,35 | 30 |
| 300 | AGR | −5,01 ± 0,48 | −0,81 ± 0,28 | 30 |
| 300 | MIX_C | +4,92 ± 0,53 | +0,09 ± 0,36 | 30 |
| 300 | MIX_N | +0,85 ± 0,44 | −0,09 ± 0,32 | 30 |
| 300 | MIX_A | −2,57 ± 0,65 | −0,67 ± 0,30 | 30 |
| 450 | EQU | +0,36 ± 1,05 | −0,44 ± 1,06 | 30 |
| 450 | CAU | +6,50 ± 1,40 | +1,16 ± 0,90 | 30 |
| 450 | AGR | −6,23 ± 1,36 | −2,11 ± 0,96 | 30 |
| 450 | MIX_C | +4,77 ± 1,21 | +0,38 ± 1,23 | 30 |
| 450 | MIX_N | +0,43 ± 1,21 | −0,37 ± 0,73 | 30 |
| 450 | MIX_A | −3,88 ± 1,35 | −1,75 ± 0,96 | 30 |
| 625 | EQU | −4,98 ± 8,46 | −3,40 ± 6,00 | 30 |
| 625 | CAU | +9,58 ± 7,64 | +5,30 ± 11,84 | 30 |
| 625 | AGR | −14,19 ± 6,26 | −9,55 ± 8,32 | 30 |
| 625 | MIX_C | +2,98 ± 6,05 | +1,60 ± 3,56 | 29 |
| 625 | MIX_N | −3,10 ± 6,96 | −0,18 ± 6,03 | 30 |
| 625 | MIX_A | −12,02 ± 9,18 | −7,92 ± 8,55 | 30 |

MIX_C/625: ambos os experimentos usam os mesmos 29 pares completos nessa tabela. A amplitude das médias por composição em 300 veículos diminuiu de 11,15 para 1,12 s (aproximadamente 90%). AGR e MIX_A apresentaram tempo médio inferior a REF em todas as 90 comparações de cada composição, mesmo com speedFactor comum. Para AGR, a vantagem média remanescente em relação à original foi de aproximadamente 16%, 34% e 67%, respectivamente; para MIX_A, 26%, 45% e 66%. São razões descritivas, não parcelas causais independentes nem evidência de significância inferencial.

## Filas na maior demanda

Extensão média agregada entre faixas, janela [0,600), em metros, 30 sementes por grupo.

| Composição | Original | Uniforme |
|---|---:|---:|
| REF | 103,12 | 103,12 |
| EQU | 66,43 | 85,10 |
| CAU | 113,52 | 127,30 |
| AGR | 58,10 | 59,99 |
| MIX_C | 80,01 | 104,11 |
| MIX_N | 79,98 | 103,40 |
| MIX_A | 51,16 | 65,58 |

Todas as composições modificadas apresentaram aumento médio de filas na demanda 625. CAU teve redução no tempo médio de viagem, mas aumento do tempo parado e das filas. As métricas não são intercambiáveis.

## Execução inacabada: MIX_C/625, seed 1027

625 veículos inseridos, 496 chegaram e 129 permaneceram ativos e parados ao final de 1800 s. Sem colisões, teleportes ou descartes. O summary registra velocidade média instantânea zero nas últimas amostras; a causa espacial do bloqueio não foi investigada.

| Indicador | Original | Uniforme |
|---|---:|---:|
| Conclusão (%) | 100 | 79,36 |
| Duração média observada (s) | 120,19 | 350,16 |
| Espera média observada (s) | 17,11 | 266,03 |
| Filas 0–600 s (m) | 121,85 | 162,38 |
| Filas 0–1800 s (m) | 46,58 | 762,31 |
| Vazão 0–600 s (veíc./h) | 2946 | 2784 |

A média dos 496 veículos que chegaram foi 99,85 s, demonstrando a limitação de considerar apenas chegadas. No grupo MIX_C/625, a comparação temporal dos 29 pares completos indicou redução de 1,25%, mas a duração observada nas 30 sementes aumentou de 110,56 para 116,89 s (+5,73%). O desvio-padrão dessa duração passou de 6,57 para 44,52 s. A espera observada aumentou de 12,33 para 23,70 s; filas de 0–1800 s, de 31,45 para 64,36 m; conclusão média, de 100% para 99,31%. Duração observada de viagens inacabadas é censurada à direita, não duração final. Não excluir nem substituir a seed.

## Segurança simulada

Frenagens de emergência (original → uniforme), por demanda:

| Composição | 300 | 450 | 625 | Total |
|---|---:|---:|---:|---:|
| REF | 5 → 5 | 5 → 5 | 10 → 10 | 20 → 20 |
| EQU | 4 → 3 | 3 → 2 | 7 → 5 | 14 → 10 |
| CAU | 4 → 4 | 8 → 3 | 11 → 9 | 23 → 16 |
| AGR | 2 → 4 | 2 → 5 | 9 → 8 | 13 → 17 |
| MIX_C | 2 → 5 | 7 → 2 | 10 → 8 | 19 → 15 |
| MIX_N | 2 → 3 | 5 → 5 | 7 → 10 | 14 → 18 |
| MIX_A | 2 → 5 | 4 → 6 | 11 → 10 | 17 → 21 |
| Total | 21 → 29 | 34 → 28 | 65 → 60 | 120 → 117 |

Não houve colisões em nenhuma coleta. Os contadores não permitem inferir risco real ou afirmar superioridade em segurança.

## Síntese para discussão com a banca

A uniformização reduziu expressivamente as diferenças de tempo de viagem, sobretudo sob menor demanda. Sob demanda elevada, diferenças relevantes permaneceram: AGR e MIX_A ainda tiveram médias inferiores a REF em todas as sementes, com vantagens médias de 9,55 e 7,92 s. Isso é compatível com a influência conjunta dos demais parâmetros e suas interações em tráfego carregado, sem individualizar suas contribuições. A uniformização não melhorou universalmente o desempenho: filas aumentaram na maior demanda e ocorreu uma retenção persistente em MIX_C. O apontamento da banca é, portanto, pertinente; a análise complementar qualifica a interpretação dos resultados do TC, mas não invalida a comparação original entre perfis multivariados.

## Rastreabilidade e limites

Arquivos locais em `output/analise/speedfactor_igual_comparacao_v1/`: base_exploratoria.csv (630 linhas), comparacao_pareada_por_seed.csv (6930), resumo_comparativo.csv (231), contrastes_ante_ref.csv (198), conferencia_ref.csv (1350) e manifesto_comparacao.json. As três ausências nas comparações por seed correspondem às métricas de viagens completas na execução inacabada. Filas, vazão, atendimento e frenagens mantêm todas as sementes. Não houve testes inferenciais novos, calibração empírica, identificação causal de parâmetros individuais nem investigação espacial da retenção. A comparação não implica recomendar condução agressiva. O TC entregue e a branch main permanecem inalterados.
