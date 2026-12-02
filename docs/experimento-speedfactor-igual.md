# Experimento exploratorio pos-banca: speedFactor comum

Nao modifica o TC entregue nem a coleta oficial. Unica alteracao comportamental: speedFactor dos perfis cauteloso e agressivo passa a 1.00, igual ao normal. speedDev permanece 0.10; portanto igualamos a distribuicao da velocidade desejada, nao a velocidade efetiva nem o fator individual de todos os veiculos.

Reutiliza exatamente as rotas e atribuicoes de perfil da coleta local oficial, com as mesmas seeds 1000–1029, demandas e opcoes SUMO 1.27.1. REF funciona como controle de reproducibilidade. A coleta oficial local deve existir. O executor recusa pasta de destino existente e confere hashes dos insumos com o snapshot oficial. O nome perfis_final.add.xml no snapshot exploratorio e mantido por compatibilidade com o consolidador, mas seu conteudo e o da variante.

## Executar (PowerShell, raiz do repositorio)

Teste opcional: 21 execucoes, pasta isolada:

    .\scripts\executar_experimento_speedfactor_igual.ps1 -Teste

Coleta completa: 630 execucoes:

    .\scripts\executar_experimento_speedfactor_igual.ps1

Validacao:

    .\scripts\validar_experimento_final_rapido.ps1 -PastaSaida ".\output\experimentos_exploratorios\speedfactor_igual_v1"

Se houver viagens nao concluidas, preservar dados e examinar antes de consolidar: o consolidador original exige viagens completas. Nao excluir seeds ou reajustar parametros.

Consolidacao e descritiva (somente se a validacao e os requisitos do consolidador forem satisfeitos):

    python .\scripts\consolidar_experimento.py --entrada .\output\experimentos_exploratorios\speedfactor_igual_v1 --saida .\output\analise\speedfactor_igual_consolidado_v1
    python .\scripts\analisar_descritivamente.py --entrada .\output\analise\speedfactor_igual_consolidado_v1\resultados_consolidacao.zip --saida .\output\analise\speedfactor_igual_descritiva_v1

Comparar as duas bases por seed, demanda e composicao; conferir primeiro REF. Comparar tambem contrastes ante REF entre variantes. A analise e exploratoria, nao decomposicao causal aditiva do efeito de cada parametro. Nao confundir ausencia de diferenciacao nominal de speedFactor com velocidades efetivas iguais. Relatorios genericos reutilizados podem conter rotulos historicos de baseline: nao incorporar ao TC final.

O executor foi derivado do original, mas precisa ser testado localmente no Windows/SUMO antes da coleta.
