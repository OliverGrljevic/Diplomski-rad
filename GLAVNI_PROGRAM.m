% GLAVNI_PROGRAM - Simulacija energetskog sustava visestambene zgrade
%
% Skript poziva module u sekvenci:
%   korisnicko_sucelje      -> parametri sustava
%   priprema_meteo_podataka -> meteoroloski niz (PVGIS)
%   prosiri_meteo           -> ciklicki nastavak na period analize
%   pokreni_simulaciju      -> modeli potrosnje, cijene, PV, EMS, baterije
%                              te energetska i financijska bilanca
%   ispis_i_prikaz          -> ispisi u konzolu i graficki prikazi
%
% Rezultati simulacije dostupni su u strukturi S, a satni nizovi u
% tablici T_out.

clearvars; close all; clc;


%% KORISNICKI PARAMETRI
[PV, ZGRADA, BAT, INV, EMS] = korisnicko_sucelje();


%% METEOROLOSKI PODACI
data = priprema_meteo_podataka();
data = prosiri_meteo(data, INV.n_god_analiza);


%% SIMULACIJA
S = pokreni_simulaciju(PV, ZGRADA, BAT, INV, EMS, data);


%% SATNI REZULTATI U TABLICI
T_out = table();
T_out.Vrijeme         = S.data.time;
T_out.Gi_Wm2          = S.data.Gi;
T_out.Temp_C          = S.data.T;
T_out.Vjetar_ms       = S.data.V;
T_out.PV_kW           = S.P_pv_kW;
T_out.PV_DC_kW        = S.pv_detalji.P_dc_kW;
T_out.PV_eff_rel      = S.pv_detalji.eff_rel;
T_out.PV_soiling      = S.pv_detalji.f_soiling;
T_out.PV_eta_inv      = S.pv_detalji.eta_inverter;
T_out.PV_gub_klip_kW  = S.pv_detalji.gub_klip_kW;
T_out.Potrosnja_kW    = S.P_pot_kW;
T_out.Pot_baza_kW     = S.pot_detalji.P_baza;
T_out.Pot_siljak_kW   = S.pot_detalji.P_siljak;
T_out.Cijena_kupnja   = S.cijena_kupnja;
T_out.Cijena_prodaja  = S.cijena_prodaja;
T_out.Je_VT           = S.cij_detalji.je_VT;
T_out.Bat_Zahtjev_kW  = S.P_bat_zahtjev;
T_out.Bat_Stvarna_kW  = S.baterija.P_stvarna_kW;
T_out.Bat_Odbijena_kW = S.baterija.P_odbijena_kW;
T_out.Bat_SoC_pct     = S.baterija.SoC * 100;
T_out.Bat_SoH_pct     = S.baterija.SoH * 100;
T_out.Bat_E_kWh       = S.baterija.E_u_bateriji;
T_out.Bat_Temp_C      = S.baterija.Temperatura;
T_out.Bat_Ciklusi     = S.baterija.ciklusi;
T_out.Bat_Gubici_kWh  = S.baterija.gubici_kWh;
T_out.Bat_OCV_V       = S.baterija.napon_OCV;
T_out.Bat_Vterm_V     = S.baterija.napon_terminal;
T_out.Bat_I_A         = S.baterija.struja_A;
T_out.Bat_R_ohm       = S.baterija.R_unutarnji;
T_out.Bat_Kap_kWh     = S.baterija.kapacitet_kWh;
T_out.Mreza_kW        = S.P_mreza_kW;
T_out.Fin_referenca   = S.rez.fin_referenca;
T_out.Fin_samo_pv     = S.rez.fin_samo_pv;
T_out.Fin_pv_bat      = S.rez.fin_pv_bat;


%% ISPIS I PRIKAZ
ispis_i_prikaz(S);
