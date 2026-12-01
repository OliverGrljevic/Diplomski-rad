function rez = fin_i_inv_analiza(P_pv_kW, P_pot_kW, P_mreza_kW, baterija, ...
                                 cijena_kupnja, cijena_prodaja, data, ...
                                 pv_detalji, PV, BAT, INV, ZGRADA, bilanca)
% FIN_I_INV_ANALIZA - Financijska i investicijska analiza energetskog sustava
%
% Izracunava satne financijske tokove za tri scenarija, energetske metrike
% (samodostatnost, samopotrosnja), NPV, IRR, period povrata, granicnu
% cijenu baterije i nivelirani trosak energije (LCOE).
%
% VAZNO: rast razine tarife kroz period analize vec je ugradjen u satne
% vektore cijena (vidjeti cijena_elektricne_energije.m), pa su godisnje
% ustede dobivene iz simulacije nominalne velicine. Zato se na njih NE
% primjenjuje dodatni faktor rasta - to bi bilo dvostruko racunanje.
% Ekstrapolacijski faktor koristi se samo ako je simulirani niz kraci od
% perioda analize.
%
% ULAZI:
%   P_pv_kW        : [N x 1] AC snaga PV sustava [kW]
%   P_pot_kW       : [N x 1] snaga potrosnje zgrade [kW]
%   P_mreza_kW     : [N x 1] mrezni tok (+ prodaja, - kupnja) [kW]
%   baterija       : struct - izlaz model_baterije()
%   cijena_kupnja  : [N x 1] kupovna cijena [EUR/kWh]
%   cijena_prodaja : [N x 1] otkupna cijena [EUR/kWh]
%   data           : struct - izlaz priprema_meteo_podataka()
%   pv_detalji     : struct - izlaz model_pv_panela()
%   PV, BAT, INV, ZGRADA : structs parametara iz korisnicko_sucelje()
%
% IZLAZ:
%   rez : struct sa svim rezultatima


    n_god = data.n_godina;

    P_prikl   = getparam(INV, 'P_prikljucak_max_kW', Inf);
    P_predaja = getparam(INV, 'P_predaja_max_kW',    Inf);

    %% ================================================================
    %% SATNI FINANCIJSKI TOKOVI - TRI SCENARIJA
    %% ================================================================

    % Scenarij 0: bez PV i baterije (sve se kupuje s mreze po tarifi)
    rez.fin_referenca = -P_pot_kW .* cijena_kupnja;

    % Scenarij 1: samo PV, bez baterije (isto ogranicenje prikljucka)
    P_mreza_pv = min(max(P_pv_kW - P_pot_kW, -P_prikl), P_predaja);
    rez.P_mreza_pv_kW = P_mreza_pv;
    rez.fin_samo_pv = P_mreza_pv .* cijena_prodaja .* (P_mreza_pv > 0) ...
                    + P_mreza_pv .* cijena_kupnja  .* (P_mreza_pv <= 0);

    % Scenarij 2: PV + baterija (upravljanje EMS-om)
    rez.fin_pv_bat = P_mreza_kW .* cijena_prodaja .* (P_mreza_kW > 0) ...
                   + P_mreza_kW .* cijena_kupnja  .* (P_mreza_kW <= 0);

    %% ================================================================
    %% GODISNJE USTEDE (prosjek po godini)
    %% ================================================================
    rez.usteda_pv     = (sum(rez.fin_samo_pv) - sum(rez.fin_referenca)) / n_god;
    rez.usteda_pv_bat = (sum(rez.fin_pv_bat)  - sum(rez.fin_referenca)) / n_god;
    rez.doprinos_bat  = (sum(rez.fin_pv_bat)  - sum(rez.fin_samo_pv))   / n_god;

    %% ================================================================
    %% ENERGETSKE METRIKE
    %% ================================================================
    rez.E_iz_mreze   = sum(abs(P_mreza_kW(P_mreza_kW < 0)));
    rez.E_pot_ukup   = sum(P_pot_kW);
    rez.self_suff    = max(0, 1 - rez.E_iz_mreze / rez.E_pot_ukup) * 100;

    rez.E_pv_ukup    = sum(P_pv_kW);
    rez.E_pv_prodano = sum(P_mreza_kW(P_mreza_kW > 0));
    rez.E_bat_gubici = baterija.gubici_kWh(end);

    % Energija odbacena zbog ogranicenja predaje u mrezu (ako je aktivno)
    if nargin >= 13 && isstruct(bilanca) && isfield(bilanca, 'E_odbacena_kWh')
        rez.E_pv_odbaceno = bilanca.E_odbacena_kWh;
    else
        rez.E_pv_odbaceno = 0;
    end

    % Samopotrosnja: udio PV energije koji u zgradi postane korisna energija.
    % Iz brojnika se iskljucuju gubici baterije i energija odbacena zbog
    % ogranicenja prikljucka, jer ni jedno ni drugo nije korisna potrosnja.
    rez.E_pv_korisno = max(0, rez.E_pv_ukup - rez.E_pv_prodano ...
                              - rez.E_bat_gubici - rez.E_pv_odbaceno);
    rez.self_consump = rez.E_pv_korisno / max(rez.E_pv_ukup, 1) * 100;
    rez.self_consump_bruto = max(0, 1 - rez.E_pv_prodano/max(rez.E_pv_ukup,1)) * 100;
    rez.udio_odbaceno = rez.E_pv_odbaceno / max(rez.E_pv_ukup, 1) * 100;

    % Metrike scenarija 1 (za usporedbu)
    rez.pv.E_iz_mreze   = sum(abs(P_mreza_pv(P_mreza_pv < 0)));
    rez.pv.E_prodano    = sum(P_mreza_pv(P_mreza_pv > 0));
    rez.pv.self_suff    = max(0, 1 - rez.pv.E_iz_mreze / rez.E_pot_ukup) * 100;
    rez.pv.self_consump = max(0, 1 - rez.pv.E_prodano / max(rez.E_pv_ukup,1)) * 100;

    %% ================================================================
    %% GODISNJE AGREGACIJE IZ SIMULACIJE
    %% ================================================================
    sim_god_vec  = year(data.time);
    sim_god_uniq = unique(sim_god_vec);
    n_god_sim    = numel(sim_god_uniq);

    usteda_god_sim    = zeros(n_god_sim, 1);
    usteda_god_sim_pv = zeros(n_god_sim, 1);
    E_pv_god          = zeros(n_god_sim, 1);
    E_pot_god         = zeros(n_god_sim, 1);
    tros_mreza_god    = zeros(n_god_sim, 1);
    for g = 1:n_god_sim
        m = sim_god_vec == sim_god_uniq(g);
        usteda_god_sim(g)    = sum(rez.fin_pv_bat(m))  - sum(rez.fin_referenca(m));
        usteda_god_sim_pv(g) = sum(rez.fin_samo_pv(m)) - sum(rez.fin_referenca(m));
        E_pv_god(g)          = sum(P_pv_kW(m));
        E_pot_god(g)         = sum(P_pot_kW(m));
        tros_mreza_god(g)    = -sum(rez.fin_referenca(m));
    end

    %% ================================================================
    %% INVESTICIJSKA STRUKTURA
    %% ================================================================
    inv.pv_kWp         = pv_detalji.P_nom_dc_kW;
    inv.cijena_pv_kWp  = INV.cijena_pv_EUR_kWp;
    inv.bat_kWh        = BAT.kapacitet_kWh;
    inv.cijena_bat_kWh = INV.cijena_bat_EUR_kWh;
    inv.pv             = inv.pv_kWp  * inv.cijena_pv_kWp;
    inv.baterija       = inv.bat_kWh * inv.cijena_bat_kWh;
    inv.montaza        = (inv.pv + inv.baterija) * INV.udio_montaze;
    inv.ukupno         = inv.pv + inv.baterija + inv.montaza;
    inv.pv_samo        = inv.pv * (1 + INV.udio_montaze);
    inv.bat_ukupno     = inv.baterija * (1 + INV.udio_montaze);
    rez.investicija    = inv;

    %% ================================================================
    %% PRIPREMA PROJEKCIJE
    %% ================================================================
    n      = INV.n_god_analiza;
    r      = INV.diskontna_stopa;
    re     = getparam(INV, 'rast_cijene_kupnja', 0);
    deg_pv = PV.deg_godisnje;
    god    = (1:n)';

    faktor_god = (1 + re) * (1 - deg_pv);
    n_sim_use  = min(n_god_sim, n);
    rez.faktor_ekstrapolacija = faktor_god;
    rez.n_sim_use             = n_sim_use;

    ustede    = projekcija(usteda_god_sim,    n, n_sim_use, faktor_god);
    ustede_pv = projekcija(usteda_god_sim_pv, n, n_sim_use, faktor_god);
    E_pv_proj = projekcija(E_pv_god,          n, n_sim_use, (1 - deg_pv));

    %% ================================================================
    %% TROSKOVI ODRZAVANJA
    %% ================================================================
    f_infl = (1 + INV.inflacija_odrzavanja) .^ ((0:n-1)');
    odrzavanje    = (inv.pv * INV.odrzavanje_pv + inv.baterija * INV.odrzavanje_bat) * f_infl;
    odrzavanje_pv = (inv.pv * INV.odrzavanje_pv) * f_infl;

    %% ================================================================
    %% ZAMJENA BATERIJE - prema ostvarenom vijeku iz simulacije
    %% ================================================================
    zamjena = zeros(n, 1);
    god_zm  = getfield_default(baterija, 'godine_zamjene', []);
    god_zm  = god_zm(god_zm >= 1 & god_zm <= n);
    for k = 1:numel(god_zm)
        gz = god_zm(k);
        zamjena(gz) = zamjena(gz) + inv.baterija * (1 - INV.pad_cijene_bat)^(gz - 1);
    end
    rez.godine_zamjene_bat = god_zm;

    %% ================================================================
    %% NPV / IRR / PERIOD POVRATA
    %% ================================================================
    df = 1 ./ (1 + r).^god;

    % --- Scenarij 2: PV + baterija ---
    neto     = ustede - odrzavanje - zamjena;
    kum_neto = cumsum(neto) - inv.ukupno;
    neto_df  = neto .* df;
    kum_pv   = cumsum(neto_df) - inv.ukupno;
    npv      = kum_pv(end);

    % --- Scenarij 1: samo PV ---
    neto_pv_samo     = ustede_pv - odrzavanje_pv;
    kum_neto_pv_samo = cumsum(neto_pv_samo) - inv.pv_samo;
    neto_pv_samo_df  = neto_pv_samo .* df;
    kum_pv_samo      = cumsum(neto_pv_samo_df) - inv.pv_samo;
    npv_pv_samo      = kum_pv_samo(end);

    rez.ustede          = ustede;
    rez.odrzavanje      = odrzavanje;
    rez.zamjena         = zamjena;
    rez.neto            = neto;
    rez.kum_neto        = kum_neto;
    rez.neto_pv         = neto_df;
    rez.kum_pv          = kum_pv;
    rez.npv             = npv;
    rez.irr             = izracun_irr([-inv.ukupno; neto]);
    rez.pp              = povrat_period(kum_neto, neto);
    rez.dpp             = povrat_period(kum_pv,   neto_df);
    rez.n_god_analiza   = n;
    rez.n_sim           = n_god_sim;
    rez.ukupna_dobit    = kum_neto(end);
    rez.ukupna_dobit_pv = kum_pv(end);

    rez.pv.ustede          = ustede_pv;
    rez.pv.odrzavanje      = odrzavanje_pv;
    rez.pv.neto            = neto_pv_samo;
    rez.pv.kum_neto        = kum_neto_pv_samo;
    rez.pv.kum_pv          = kum_pv_samo;
    rez.pv.npv             = npv_pv_samo;
    rez.pv.irr             = izracun_irr([-inv.pv_samo; neto_pv_samo]);
    rez.pv.pp              = povrat_period(kum_neto_pv_samo, neto_pv_samo);
    rez.pv.dpp             = povrat_period(kum_pv_samo,      neto_pv_samo_df);
    rez.pv.ukupna_dobit    = kum_neto_pv_samo(end);
    rez.pv.ukupna_dobit_pv = kum_pv_samo(end);

    %% ================================================================
    %% MARGINALNA ANALIZA BATERIJE
    %% ================================================================
    % Razlika NPV-a dvaju scenarija pokazuje je li dodavanje baterije
    % stvorilo ili unistilo vrijednost.
    rez.bat.npv_marginalni = npv - npv_pv_samo;
    rez.bat.isplativa      = rez.bat.npv_marginalni > 0;

    % --- Granicna cijena baterije ---
    % S jedinicnom cijenom baterije skalira se cijela skupina troskova:
    % pocetna investicija (s udjelom montaze), svaka zamjena i godisnje
    % odrzavanje baterijskog dijela. Sadasnja vrijednost tih troskova
    % linearna je u jedinicnoj cijeni: PC(c) = c * C_nom * K, gdje je
    K = (1 + INV.udio_montaze);                        % pocetna investicija
    for k = 1:numel(god_zm)
        gz = god_zm(k);
        K = K + (1 - INV.pad_cijene_bat)^(gz - 1) * df(gz);   % zamjene
    end
    K = K + INV.odrzavanje_bat * sum(f_infl .* df);    % odrzavanje

    rez.bat.K_trosak = K;
    % Sadasnja vrijednost koristi baterije (neovisna o njezinoj cijeni)
    rez.bat.korist_sadasnja = rez.bat.npv_marginalni + inv.bat_kWh * ...
                              INV.cijena_bat_EUR_kWh * K;
    % Cijena pri kojoj je marginalni NPV jednak nuli
    rez.bat.cijena_granicna_EUR_kWh = rez.bat.korist_sadasnja / ...
                                      max(inv.bat_kWh * K, 1e-9);

    %% ================================================================
    %% LCOE - NIVELIRANI TROSAK ENERGIJE
    %% ================================================================
    % LCOE = (investicija + diskontirani troskovi) / diskontirana proizvodnja
    tros_df_pvbat = sum((odrzavanje + zamjena) .* df);
    tros_df_pv    = sum(odrzavanje_pv .* df);
    E_df          = sum(E_pv_proj .* df);
    rez.lcoe_pv_bat = (inv.ukupno  + tros_df_pvbat) / max(E_df, 1e-9);
    rez.lcoe_pv     = (inv.pv_samo + tros_df_pv)    / max(E_df, 1e-9);

    %% ================================================================
    %% NIVELIRANA CIJENA ENERGIJE IZ MREZE (usporediva s LCOE)
    %% ================================================================
    % Oba pokazatelja diskontiraju se istom stopom, pa su usporedivi:
    % LCOE je trosak vlastite proizvodnje, a nivelirana cijena mreze
    % trosak iste energije kupljene po tarifi.
    tros_mreza_proj = projekcija(tros_mreza_god, n, n_sim_use, 1 + re);
    E_pot_proj      = projekcija(E_pot_god,      n, n_sim_use, 1.0);
    rez.cijena_mreze_nivelirana = sum(tros_mreza_proj .* df) / ...
                                  max(sum(E_pot_proj .* df), 1e-9);
    rez.cijena_kupnja_god1   = tros_mreza_god(1) / max(E_pot_god(1), 1e-9);
    rez.cijena_prodaja_prosj = mean(cijena_prodaja);
end

% ====================================================================
function v = projekcija(v_sim, n, n_sim_use, faktor)
% Prvih n_sim_use godina uzima se iz simulacije; ostatak se ekstrapolira.
    v = zeros(n, 1);
    v(1:n_sim_use) = v_sim(1:n_sim_use);
    for g = (n_sim_use + 1):n
        v(g) = v(g-1) * faktor;
    end
end

% ====================================================================
function pp = povrat_period(kum, neto_god)
% Period povrata s linearnom interpolacijom unutar godine.
    idx = find(kum >= 0, 1, 'first');
    if isempty(idx)
        pp = Inf;
    elseif idx == 1
        pp = abs(kum(1) - neto_god(1)) / max(neto_god(1), 1e-9);
    else
        pp = (idx - 1) + (-kum(idx - 1)) / max(neto_god(idx), 1e-9);
    end
end

% ====================================================================
function irr = izracun_irr(cf)
% Interna stopa povrata: trazi promjenu predznaka NPV-a na sirokom
% intervalu, pa tek onda poziva fzero.
    n = numel(cf) - 1;
    f = @(rr) sum(cf ./ (1 + rr).^(0:n)');
    kandidati = [-0.95 -0.5 -0.2 -0.05 0.0001 0.05 0.2 0.5 1 3 10];
    vr = arrayfun(f, kandidati);
    irr = NaN;
    for k = 1:numel(kandidati)-1
        if sign(vr(k)) ~= sign(vr(k+1)) && isfinite(vr(k)) && isfinite(vr(k+1))
            try
                irr = fzero(f, [kandidati(k) kandidati(k+1)]);
            catch
                irr = NaN;
            end
            return
        end
    end
end

% ====================================================================
function val = getparam(s, ime, zadano)
    if isstruct(s) && isfield(s, ime), val = s.(ime); else, val = zadano; end
end

% ====================================================================
function val = getfield_default(s, ime, zadano)
    if isstruct(s) && isfield(s, ime), val = s.(ime); else, val = zadano; end
end
