function S = pokreni_simulaciju(PV, ZGRADA, BAT, INV, EMS, data)
% POKRENI_SIMULACIJU - Jedan prolaz simulacije energetskog sustava zgrade
%
% Funkcija povezuje sve modele u lanac i vraca sve rezultate u jednoj
% strukturi. Izdvojena je iz glavnog skripta kako bi se isti lanac mogao
% pozivati i iz analize osjetljivosti, bez dupliciranja koda.
%
% Ispis modula u konzolu moze se potisnuti na strani pozivatelja
% (npr. evalc), pa sama funkcija ne upravlja ispisom.
%
% ULAZI:
%   PV, ZGRADA, BAT, INV, EMS : parametarske strukture (korisnicko_sucelje)
%   data : (opcionalno) struct meteoroloskih podataka; ako se ne zada,
%          ucitava se iz CSV-a i prosiruje na INV.n_god_analiza
%
% IZLAZ:
%   S : struct sa svim rezultatima simulacije

    if nargin < 6 || isempty(data)
        data = priprema_meteo_podataka();
        data = prosiri_meteo(data, INV.n_god_analiza);
    end

    broj_stanova = ZGRADA.broj_stanova;

    %% --- MODEL POTROSNJE ZGRADE ---
    pot_params.kWh_stan_god = ZGRADA.kWh_stan_god;
    pot_params.sigma_stan   = ZGRADA.sigma_stan;
    pot_params.pomak_faze_h = ZGRADA.pomak_faze_h;
    pot_params.sjeme_rng    = ZGRADA.sjeme_rng;
    if isfield(ZGRADA, 'udio_toplinske_pumpe')
        pot_params.udio_toplinske_pumpe = ZGRADA.udio_toplinske_pumpe;
    end
    [P_pot_kW, pot_detalji] = model_potrosaca_nko(data, broj_stanova, pot_params);

    %% --- MODEL CIJENE ELEKTRICNE ENERGIJE ---
    [cijena_kupnja, cijena_prodaja, cij_detalji] = cijena_elektricne_energije(data, INV);

    %% --- MODEL FOTONAPONSKOG SUSTAVA ---
    pv_params.eff_stc      = PV.eff_stc;
    pv_params.deg_godisnje = PV.deg_godisnje;
    pv_params.dc_ac_ratio  = PV.dc_ac_ratio;
    pv_params.eta_inv_max  = PV.eta_inv_max;
    [P_pv_kW, pv_detalji] = model_pv_panela(data.Gi, data.T, data.V, ...
                                            data.time, PV.povrsina_m2, pv_params);

    %% --- EMS ---
    [P_bat_zahtjev, ems_detalji] = ems(P_pv_kW, P_pot_kW, cijena_kupnja, ...
                                       cijena_prodaja, data.time, EMS);

    %% --- MODEL BATERIJE ---
    baterija = model_baterije(P_bat_zahtjev, data.time, BAT);

    %% --- ENERGETSKA BILANCA ---
    % Tok prema mrezi prije ogranicenja prikljucne snage
    P_bruto_kW = P_pv_kW - P_pot_kW - baterija.P_stvarna_kW;

    % Ogranicenje prikljucne snage vrijedi u oba smjera
    P_mreza_kW = min(max(P_bruto_kW, -EMS.P_prikljucak_max_kW), EMS.P_predaja_max_kW);

    % Energija koju prikljucak ne moze prenijeti - evidentira se, ne nestaje
    bilanca.E_nepokriveno_kWh = sum(max(0, -P_bruto_kW - EMS.P_prikljucak_max_kW));
    bilanca.E_odbacena_kWh    = sum(max(0,  P_bruto_kW - EMS.P_predaja_max_kW));
    bilanca.sati_nepokriveno  = sum(-P_bruto_kW - EMS.P_prikljucak_max_kW > 1e-6);
    bilanca.sati_odbaceno     = sum( P_bruto_kW - EMS.P_predaja_max_kW > 1e-6);
    bilanca.P_bruto_min_kW    = min(P_bruto_kW);
    bilanca.P_bruto_max_kW    = max(P_bruto_kW);
    bilanca.rezidual_kWh = sum(P_pv_kW) - sum(P_pot_kW) - sum(baterija.P_stvarna_kW) ...
                           - sum(P_mreza_kW) - bilanca.E_odbacena_kWh ...
                           + bilanca.E_nepokriveno_kWh;

    if bilanca.E_nepokriveno_kWh > 0 || bilanca.E_odbacena_kWh > 0
        fprintf(['[Bilanca] Ogranicenje prikljucka (%.0f kW): nepokriveno %.0f kWh (%d h), ' ...
                 'odbaceno %.0f kWh (%d h)\n'], EMS.P_prikljucak_max_kW, ...
                bilanca.E_nepokriveno_kWh, bilanca.sati_nepokriveno, ...
                bilanca.E_odbacena_kWh, bilanca.sati_odbaceno);
    else
        fprintf(['[Bilanca] Ogranicenje prikljucka (%.0f kW) nije aktivno ' ...
                 '(raspon %.1f do %.1f kW).\n'], EMS.P_prikljucak_max_kW, ...
                bilanca.P_bruto_min_kW, bilanca.P_bruto_max_kW);
    end

    %% --- FINANCIJSKA I INVESTICIJSKA ANALIZA ---
    % Ogranicenja prikljucka prenose se u financijsku analizu kako bi
    % scenarij "samo PV" bio ocijenjen pod istim mreznim uvjetima.
    INV.P_prikljucak_max_kW = EMS.P_prikljucak_max_kW;
    INV.P_predaja_max_kW    = EMS.P_predaja_max_kW;

    rez = fin_i_inv_analiza(P_pv_kW, P_pot_kW, P_mreza_kW, baterija, ...
                            cijena_kupnja, cijena_prodaja, data, ...
                            pv_detalji, PV, BAT, INV, ZGRADA, bilanca);
    rez.bilanca = bilanca;

    %% --- PAKIRANJE REZULTATA ---
    S.data           = data;
    S.P_pv_kW        = P_pv_kW;
    S.P_pot_kW       = P_pot_kW;
    S.P_bruto_kW     = P_bruto_kW;
    S.P_mreza_kW     = P_mreza_kW;
    S.P_bat_zahtjev  = P_bat_zahtjev;
    S.cijena_kupnja  = cijena_kupnja;
    S.cijena_prodaja = cijena_prodaja;
    S.baterija       = baterija;
    S.pv_detalji     = pv_detalji;
    S.pot_detalji    = pot_detalji;
    S.cij_detalji    = cij_detalji;
    S.ems_detalji    = ems_detalji;
    S.rez            = rez;
    S.bilanca        = bilanca;
    S.PV = PV;  S.ZGRADA = ZGRADA;  S.BAT = BAT;  S.INV = INV;  S.EMS = EMS;
end
