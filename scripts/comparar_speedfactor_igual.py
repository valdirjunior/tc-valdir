#!/usr/bin/env python3
"""Comparacao exploratoria pos-banca, sem modificar a coleta ou o TC.
Python >= 3.10; somente biblioteca padrao. Reutiliza o consolidador oficial
para execucoes completas e a mesma extracao de filas para as inacabadas.
"""
import argparse
import csv
import json
import math
import statistics as st
from collections import Counter
from pathlib import Path
import xml.etree.ElementTree as ET
import consolidar_experimento as c

KEYS = ("seed", "demand_vehicles", "scenario")
TRIP = ("travel_time_mean_s", "trip_speed_mean_kmh", "waiting_time_mean_s")
METRICS = (*TRIP, "queue_total_mean_m_0_600", "completion_flow_vph_0_600",
           "queue_total_mean_m_0_1800", "completed_share_pct_0_1800",
           "observed_duration_mean_s", "observed_waiting_mean_s",
           "emergency_braking_count", "running_end")
REF_METRICS = (*METRICS, "completed_count_0_600", "completed_count_0_1800",
               "collision_count", "teleport_count")

class Sink:
    def writerow(self, row):
        pass

def key(row):
    return int(row["seed"]), int(row["demand_vehicles"]), row["scenario"]

def mean(xs):
    return st.fmean(xs) if xs else None

def sd(xs):
    return st.stdev(xs) if len(xs) > 1 else None

def write(path, rows):
    c.require(bool(rows), f"Sem linhas: {path}")
    fields = list(dict.fromkeys(k for row in rows for k in row))
    with path.open("x", encoding="utf-8-sig", newline="") as f:
        w = csv.DictWriter(f, fieldnames=fields, delimiter=";")
        w.writeheader()
        for row in rows:
            w.writerow({k: c.csv_value(v) for k, v in row.items()})

def value(row, name):
    x = row.get(name)
    return None if x is None or x == "" else float(x)

def normalize(row):
    """Complete-run metrics unchanged, plus explicitly observed metrics."""
    d = int(row["demand_vehicles"])
    row["completed_count_0_1800"] = int(row["completed_count_0_1800"])
    c.require(row["completed_count_0_1800"] == d, "Base completa esperada")
    row["running_end"] = 0
    row["complete_run"] = True
    row["trip_speed_mean_kmh"] = float(row["trip_speed_mean_mps"]) * 3.6
    row["observed_duration_mean_s"] = float(row["travel_time_mean_s"])
    row["observed_waiting_mean_s"] = float(row["waiting_time_mean_s"])
    row["completed_only_travel_mean_s"] = float(row["travel_time_mean_s"])
    row["completed_only_waiting_mean_s"] = float(row["waiting_time_mean_s"])
    row["completed_only_speed_mean_kmh"] = row["trip_speed_mean_kmh"]
    return row

def partial(folder, k, lanes, compositions, sink):
    """Only accept unfinished, inserted trips, never removals or missing IDs."""
    s, d, scenario = k
    for filename in c.REQUIRED:
        c.require((folder / filename).is_file(), f"Arquivo ausente: {filename}")
    c.check_configuration(folder, k)
    base = c.vehicle_map(folder.parent / "demanda" / "base.rou.xml")
    routes = c.vehicle_map(folder / "rotas.rou.xml")
    c.require(len(base) == d and set(base) == set(routes), "IDs da demanda divergem")
    for ident in routes:
        c.require(c.canonical(base[ident], True) == c.canonical(routes[ident], True), f"Rota/partida mudou: {ident}")
        c.require(0 <= c.number(routes[ident], "depart") < 600, "Partida fora da janela")
    counts = Counter(x.get("type") for x in routes.values())
    c.require(dict(counts) == {k:v for k,v in c.composition_counts(d, compositions[scenario]).items() if v}, "Composicao incorreta")
    trips = c.xml(folder / "tripinfo.xml").findall("tripinfo")
    ids = Counter(t.get("id") for t in trips)
    c.require(len(trips) == len(ids) == d and set(ids) == set(routes), "IDs de tripinfo divergem")
    completed, unfinished = [], []
    for t in trips:
        ident = t.get("id")
        c.require(t.get("vType") == routes[ident].get("type"), "Tipo divergente")
        a, dep, dur, dist, wait, delay = (c.number(t, x) for x in ("arrival","depart","duration","routeLength","waitingTime","departDelay"))
        c.require(0 <= dep < 1800 and dur > 0 and dist >= 0 and 0 <= wait <= dur + .01 and delay >= 0, f"Registro invalido: {ident}")
        c.require(abs(dep-c.number(routes[ident],"depart")-delay)<=.015 and c.number(t,"stopTime")==0, f"Partida/parada invalida: {ident}")
        if a >= 0:
            c.require(t.get("vaporized") == "" and a < 1800 and dist > 0 and abs(a-dep-dur)<=.015, f"Chegada/remocao invalida: {ident}")
            completed.append((a,dur,dist,wait))
        else:
            c.require(a == -1 and abs(1800-dep-dur)<=.12, f"Duracao censurada invalida: {ident}")
            unfinished.append((a,dur,dist,wait))
    n, u = len(completed), len(unfinished)
    c.require(u > 0 and n+u == d, "Classificacao inesperada")
    stats = c.xml(folder / "stats.xml")
    veh, saf, tel, tripstats, perf = (stats.find(x) for x in ("vehicles","safety","teleports","vehicleTripStatistics","performance"))
    c.require(all(x is not None for x in (veh,saf,tel,tripstats,perf)), "stats incompleto")
    c.require([c.integer(veh,x) for x in ("loaded","inserted","running","waiting")] == [d,d,u,0], "Contadores stats divergentes")
    c.require(c.integer(tripstats,"count")==d and c.number(perf,"begin")==0 and c.number(perf,"end")==1800, "Populacao/horizonte stats divergente")
    all_trips = completed+unfinished
    obs_dur = st.fmean(x[1] for x in all_trips)
    obs_wait = st.fmean(x[3] for x in all_trips)
    for name, val in (("duration",obs_dur),("waitingTime",obs_wait)):
        c.require(abs(c.number(tripstats,name)-val)<=.010001, f"Media observada diverge: {name}")
    c.require(abs(c.number(tripstats,"totalTravelTime")-sum(x[1] for x in all_trips))<=.005*(d+1)+1e-7, "Total de duracao diverge")
    last, samples = None, 0
    for _, node in ET.iterparse(folder/"summary.xml", events=("end",)):
        if node.tag != "step":
            continue
        c.require(abs(c.number(node,"time")-samples)<1e-8, "Grade summary invalida")
        last = dict(node.attrib)
        samples += 1
        node.clear()
    c.require(samples==1800 and last is not None, "Summary incompleto")
    c.require([int(last[x]) for x in ("loaded","inserted","arrived","ended","running","waiting","discarded")] == [d,d,n,n,u,0,0], "Contadores summary divergentes ou remocao")
    collisions = c.integer(saf,"collisions")
    teleports = c.integer(tel,"total")
    c.require(collisions==0 and teleports==0 and int(last["collisions"])==0 and int(last["teleports"])==0, "Inspecionar colisoes/teleportes")
    c.require(len(c.xml(folder/"collisions.xml").findall("collision"))==collisions, "XML colisoes divergente")
    braking = c.integer(saf,"emergencyBraking")
    events = {(i,float(t)) for i,t in c.BRAKING.findall(c.read_text(folder/"warnings.log"))}
    c.require(len(events)==braking,"Avisos de frenagem divergentes")
    row = dict(zip(KEYS,k))
    row.update(complete_run=False, running_end=u, trip_count=n,
        completed_count_0_600=c.count_arrivals([x[0] for x in completed],600),
        completed_count_0_1800=n, completed_share_pct_0_1800=100*n/d,
        observed_duration_mean_s=obs_dur, observed_waiting_mean_s=obs_wait,
        unfinished_observed_duration_mean_s=mean([x[1] for x in unfinished]),
        unfinished_observed_waiting_mean_s=mean([x[3] for x in unfinished]),
        completed_only_travel_mean_s=mean([x[1] for x in completed]),
        completed_only_waiting_mean_s=mean([x[3] for x in completed]),
        completed_only_speed_mean_kmh=mean([3.6*x[2]/x[1] for x in completed]),
        travel_time_mean_s=None, waiting_time_mean_s=None, trip_speed_mean_kmh=None,
        network_clearance_after600_s=None, emergency_braking_count=braking,
        collision_count=collisions, teleport_count=teleports,
        demand_base_sha256=c.sha256(folder.parent/"demanda"/"base.rou.xml"),
        validation_status="OK_INACABADA", halting_end=int(last["halting"]))
    row["completion_flow_vph_0_600"] = 6*row["completed_count_0_600"]
    row["completion_flow_vph_0_1800"] = 2*n
    c.queues_metrics(folder,lanes,row,sink)
    return row

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--entrada",type=Path,default=Path("output/experimentos_exploratorios/speedfactor_igual_v1"))
    p.add_argument("--oficial",type=Path,default=Path("output/analise/baseline_v1_consolidado_v1/base_execucoes.csv"))
    p.add_argument("--saida",type=Path,default=Path("output/analise/speedfactor_igual_comparacao_v1"))
    args=p.parse_args()
    base,out=args.entrada.resolve(),args.saida.resolve()
    c.require(not out.exists() and not out.is_relative_to(base) and not base.is_relative_to(out), "Use nova pasta de analise separada")
    c.require("speedfactor_igual" in base.name, "Entrada deve ser a variante exploratoria")
    lanes,comps,hashes=c.load_snapshot(base)
    types=c.xml(base/"_config_snapshot"/"perfis_final.add.xml").findall("vType")
    c.require(len(types)==3 and all(t.get("speedFactor")=="1.00" and t.get("speedDev")=="0.10" for t in types),"Snapshot nao corresponde a variante")
    c.load_registry(base)
    runs,_=c.discover(base,False)
    with args.oficial.open(encoding="utf-8-sig",newline="") as f:
        original=[normalize(r) for r in csv.DictReader(f,delimiter=";")]
    old={key(r):r for r in original}
    c.require(len(old)==len(original)==630 and set(old)=={k for k,_ in runs},"Matrizes nao coincidem")
    rows=[]
    for idx,(k,folder) in enumerate(runs,1):
        running=c.integer(c.xml(folder/"stats.xml").find("vehicles"),"running")
        if running:
            row=partial(folder,k,lanes,comps,Sink())
        else:
            row,_,_=c.process_run(base,k,folder,lanes,comps,Sink())
            row=normalize(row)
        c.require(row["demand_base_sha256"]==old[k]["demand_base_sha256"],f"Demanda-base divergente: {k}")
        rows.append(row)
        if idx==1 or idx%30==0 or idx==630 or running:
            print(f"{idx}/630; {k}; ativos={running}",flush=True)
    new={key(r):r for r in rows}
    # REF is an unchanged control: compare every selected indicator.
    ref_checks=[]
    for k in old:
        if k[2]!="REF": continue
        for m in REF_METRICS:
            a,b=value(old[k],m),value(new[k],m)
            ok=a is not None and b is not None and math.isclose(a,b,rel_tol=1e-10,abs_tol=1e-8)
            ref_checks.append(dict(zip(KEYS,k),metric=m,official=a,variant=b,match=ok))
    c.require(all(r["match"] for r in ref_checks),"REF divergiu: interrompido; inspecionar antes de interpretar")
    groups=[]; contrasts=[]; paired=[]
    for k in old:
        for m in METRICS:
            a,b=value(old[k],m),value(new[k],m)
            paired.append(dict(zip(KEYS,k),metric=m,official=a,variant=b,delta=None if a is None or b is None else b-a))
    for d in c.DEMANDS:
        for scenario in c.SCENARIOS:
            for m in METRICS:
                pairs=[(value(old[(s,d,scenario)],m),value(new[(s,d,scenario)],m)) for s in c.SEEDS]
                valid=[(a,b) for a,b in pairs if a is not None and b is not None]
                a=[x[0] for x in valid]; b=[x[1] for x in valid]; delta=[y-x for x,y in valid]
                groups.append(dict(demand_vehicles=d,scenario=scenario,metric=m,n_pairs=len(valid),
                    n_missing=30-len(valid),official_mean=mean(a),official_sd=sd(a),variant_mean=mean(b),variant_sd=sd(b),
                    mean_delta=mean(delta),sd_delta=sd(delta),
                    pct_change_of_matched_means=100*(mean(b)-mean(a))/mean(a) if a and mean(a)!=0 else None))
                if scenario=="REF": continue
                quadruples=[(value(old[(s,d,scenario)],m),value(old[(s,d,"REF")],m),
                             value(new[(s,d,scenario)],m),value(new[(s,d,"REF")],m)) for s in c.SEEDS]
                q=[x for x in quadruples if all(y is not None for y in x)]
                ao=[a-r for a,r,b,t in q]; bn=[b-t for a,r,b,t in q]
                contrasts.append(dict(demand_vehicles=d,scenario=scenario,metric=m,n_pairs=len(q),n_missing=30-len(q),
                    official_contrast_mean=mean(ao),variant_contrast_mean=mean(bn),
                    mean_change_in_contrast=mean([b-a for a,b in zip(ao,bn)]),
                    official_contrast_sd=sd(ao),variant_contrast_sd=sd(bn)))
    out.mkdir(parents=True)
    write(out/"base_exploratoria.csv",rows)
    write(out/"comparacao_pareada_por_seed.csv",paired)
    write(out/"resumo_comparativo.csv",groups)
    write(out/"contrastes_ante_ref.csv",contrasts)
    write(out/"conferencia_ref.csv",ref_checks)
    incomplete=[{k:r[k] for k in (*KEYS,"running_end","completed_count_0_1800","observed_duration_mean_s","observed_waiting_mean_s","completed_only_travel_mean_s","halting_end")} for r in rows if not r["complete_run"]]
    manifest=dict(scope="EXPLORATORIO_POS_BANCA",runs=len(rows),incomplete_runs=incomplete,ref_runs=90,ref_checks=len(ref_checks),
        emergency_braking_official=sum(int(r["emergency_braking_count"]) for r in original),
        emergency_braking_variant=sum(int(r["emergency_braking_count"]) for r in rows),
        official_csv_sha256=c.sha256(args.oficial),snapshot_hashes=hashes,
        notes=["Todas as 630 execucoes preservadas. Viagem/velocidade/espera completas: pares com conclusao integral; n explicitado.",
               "Duracao e espera observadas ate chegada ou horizonte: todas as seeds; duracao censurada e limite inferior da duracao final, nao media de viagens completas.",
               "Filas, vazao, atendimento e frenagens: todas as 30 seeds por grupo. Sem imputacao ou testes inferenciais.",
               "REF conferido nos indicadores selecionados; nao e verificacao de identidade de todos os XMLs."])
    (out/"manifesto_comparacao.json").write_text(json.dumps(manifest,ensure_ascii=False,indent=2),encoding="utf-8")
    print(json.dumps(manifest,ensure_ascii=False,indent=2))
    print(f"Resultados: {out}")
    for r in groups:
        if r["metric"] in (*TRIP,"queue_total_mean_m_0_600","completion_flow_vph_0_600"):
            print(f'{r["demand_vehicles"]} {r["scenario"]:5} {r["metric"]:30} n={r["n_pairs"]} oficial={r["official_mean"]:.3f} igual={r["variant_mean"]:.3f} delta={r["mean_delta"]:+.3f}')

if __name__=="__main__":
    main()
