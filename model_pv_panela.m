function [P_ac_kW, detalji] = model_pv_panela(G, Ta, W, time, povrsina, params)
% MODEL_PV_PANELA - Fizikalni model fotonaponskog sustava
%
% Implementira:
%   - termalni model celije (Faiman)
%   - empirijski model relativne ucinkovitosti (Huld i dr., 2011.)
%   - starenje panela (linearni model)
%   - zaprljanje (sezonski model)
%   - gubitke invertera (krivulja ucinkovitosti) i gubitke od ogranicenja
%     izlazne snage invertera (engl. clipping), odvojeno iskazane
%   - ostale sistemske gubitke (kabeli, neuskladjenost)
%
% Energetska bilanca zatvara se egzaktno:
%   P_dc_neto = P_ac + gubitak_klipanja + gubitak_pretvorbe
%
% ULAZI:
%   G        : [N x 1] iradijancija u ravnini panela G(i) [W/m2]
%   Ta       : [N x 1] temperatura zraka [C]
%   W        : [N x 1] brzina vjetra [m/s]
%   time     : [N x 1] datetime vektor
%   povrsina : [1 x 1] povrsina PV panela [m2]
%   params   : (opcionalno) struct s parametrima
%
% IZLAZI:
%   P_ac_kW  : [N x 1] AC izlazna snaga [kW]
%   detalji  : struct s medjurezultatima i analizom gubitaka

    if nargin < 6, params = struct(); end

    %% --- PARAMETRI ---
    eff_stc = getparam(params, 'eff_stc', 0.225);   % ucinkovitost pri STC [-]

    % Koeficijenti Huld modela (kristalni silicij, c-Si)
    k1 = getparam(params, 'k1', -0.017237);
    k2 = getparam(params, 'k2', -0.040465);
    k3 = getparam(params, 'k3', -0.004702);
    k4 = getparam(params, 'k4',  0.000149);
    k5 = getparam(params, 'k5',  0.000170);
    k6 = getparam(params, 'k6',  0.000005);

    % Faiman termalni model
    U0    = getparam(params, 'U0', 26.9);     % [W/(m2 K)]  kondukcija i slobodna konvekcija
    U1    = getparam(params, 'U1',  6.2);     % [W s/(m3 K)] prisilna konvekcija vjetrom
    W_min = getparam(params, 'W_min', 0.1);   % [m/s] donja granica brzine vjetra u modelu
                                              %       (sprjecava dijeljenje s U0 pri V = 0)

    % Starenje
    deg_god = getparam(params, 'deg_godisnje', 0.005);

    % Inverter - koeficijenti gubitaka prema Schmidt-Sauerovu modelu:
    %   p_gub = a + b*p + c*p^2   (normalizirano na nazivnu izmjenicnu snagu)
    % a - vlastita potrosnja i gubici u praznom hodu
    % b - gubici proporcionalni snazi (pad napona na poluvodicima)
    % c - omski gubici
    a_inv = getparam(params, 'inv_a', 0.0040);
    b_inv = getparam(params, 'inv_b', 0.0096);
    c_inv = getparam(params, 'inv_c', 0.0160);
    dc_ac_ratio = getparam(params, 'dc_ac_ratio', 1.20);

    % Sistemski gubici
    f_kablovi  = getparam(params, 'f_kablovi',  0.98);
    f_mismatch = getparam(params, 'f_mismatch', 0.98);

    % Zaprljanje (maksimum zimi, minimum ljeti)
    soiling_amp  = getparam(params, 'soiling_amp',  0.04);
    soiling_mean = getparam(params, 'soiling_mean', 0.97);

    G  = G(:);  Ta = Ta(:);  W = W(:);  time = time(:);
    N  = numel(G);

    % Nominalne snage sustava
    P_nom_dc = povrsina * eff_stc;        % [kWp] = A[m2] * eta[-] * G_ref[1 kW/m2]
    P_nom_ac = P_nom_dc / dc_ac_ratio;    % [kW]  nominalna AC snaga invertera

    dan_aktivan = G > 0;

    %% --- 1. TEMPERATURA CELIJE (Faiman) ---
    T_cell = Ta;
    T_cell(dan_aktivan) = Ta(dan_aktivan) + ...
        G(dan_aktivan) ./ (U0 + U1 * max(W(dan_aktivan), W_min));

    %% --- 2. RELATIVNA UCINKOVITOST (Huld) ---
    eff_rel = zeros(N, 1);
    Gp   = G(dan_aktivan) / 1000;              % normalizirana iradijancija
    Tp   = T_cell(dan_aktivan) - 25;           % odmak od STC temperature
    lnG  = log(max(Gp, 1e-6));
    e_rel = 1 + k1*lnG + k2*lnG.^2 + k3*Tp + ...
                k4*Tp.*lnG + k5*Tp.*lnG.^2 + k6*Tp.^2;
    eff_rel(dan_aktivan) = max(0, e_rel);

    %% --- 3. BRUTO DC SNAGA PANELA ---
    P_dc_bruto = (G / 1000) * povrsina * eff_stc .* eff_rel;   % [kW]

    %% --- 4. FAKTORI GUBITAKA ---
    godine_rada = years(time - time(1));
    f_starenje  = (1 - deg_god) .^ godine_rada;

    doy       = day(time, 'dayofyear');
    f_soiling = min(1.0, soiling_mean - soiling_amp * cos(2*pi*(doy - 15)/365));

    f_sistem = f_kablovi * f_mismatch;

    P_dc_neto = P_dc_bruto .* f_starenje .* f_soiling * f_sistem;

    %% --- 5. INVERTER: IZLAZNA SNAGA IZ MODELA GUBITAKA ---
    % Sve velicine normirane su na nazivnu izmjenicnu snagu invertera:
    %   p_ul = p_iz + a + b*p_iz + c*p_iz^2
    % Rjesavanjem po p_iz dobiva se izlazna snaga za zadani ulaz.
    p_ul = P_dc_neto / P_nom_ac;

    p_iz = zeros(N, 1);
    m_rad = p_ul > a_inv;                 % iznad praga pokretanja
    disc  = (1 + b_inv)^2 + 4*c_inv*(p_ul(m_rad) - a_inv);
    p_iz(m_rad) = (-(1 + b_inv) + sqrt(disc)) / (2*c_inv);

    % Ogranicenje izlazne snage invertera
    p_iz = max(0, min(p_iz, 1.0));

    P_ac_kW = p_iz * P_nom_ac;

    %% --- 6. RAZDVAJANJE GUBITAKA ---
    % Istosmjerna snaga koju inverter stvarno pretvara pri izlazu p_iz
    p_ul_isk = p_iz + a_inv + b_inv*p_iz + c_inv*p_iz.^2;
    p_ul_isk(p_iz <= 0) = 0;
    P_dc_iskoristen = p_ul_isk * P_nom_ac;

    % Klipanje je djelatno samo kada je izlaz na nazivnoj snazi, a ulaz
    % veci od onoga koji je za to potreban.
    gub_klip = zeros(N, 1);
    m_klip = (p_iz >= 1 - 1e-12) & (p_ul > p_ul_isk);
    gub_klip(m_klip) = P_dc_neto(m_klip) - P_dc_iskoristen(m_klip);

    % Sve ostalo izmedju istosmjerne i izmjenicne strane je gubitak pretvorbe
    % (ukljucuje i sate u kojima je inverter ispod praga pokretanja).
    gub_konv = P_dc_neto - P_ac_kW - gub_klip;

    % Trenutna ucinkovitost (za prikaz)
    eta_inv = zeros(N, 1);
    m_eta = P_dc_iskoristen > 0;
    eta_inv(m_eta) = P_ac_kW(m_eta) ./ P_dc_iskoristen(m_eta);

    %% --- PAKIRANJE DETALJA ---
    detalji.P_dc_bruto_kW = P_dc_bruto;
    detalji.P_dc_kW       = P_dc_neto;
    detalji.T_cell        = T_cell;
    detalji.eff_rel       = eff_rel;
    detalji.f_soiling     = f_soiling;
    detalji.f_starenje    = f_starenje;
    detalji.eta_inverter  = eta_inv;
    detalji.P_nom_dc_kW   = P_nom_dc;
    detalji.P_nom_ac_kW   = P_nom_ac;
    detalji.gub_klip_kW   = gub_klip;
    detalji.gub_konv_kW   = gub_konv;

    %% --- ANALIZA GUBITAKA ---
    n_god = years(time(end) - time(1));
    if n_god < 0.1, n_god = 1; end

    E_stc    = sum(G) / 1000 * P_nom_dc / 1000;    % [MWh] prinos pri eta_stc bez gubitaka
    E_bruto  = sum(P_dc_bruto) / 1000;             % [MWh] nakon Huld (osvjetljenje + temperatura)
    E_dc     = sum(P_dc_neto)  / 1000;             % [MWh] nakon starenja, zaprljanja, kabela
    E_ac     = sum(P_ac_kW)    / 1000;             % [MWh] na izlazu invertera
    E_klip   = sum(gub_klip)   / 1000;
    E_konv   = sum(gub_konv)   / 1000;

    detalji.E_stc_MWh   = E_stc;
    detalji.E_bruto_MWh = E_bruto;
    detalji.E_dc_MWh    = E_dc;
    detalji.E_ac_MWh    = E_ac;
    detalji.E_klip_MWh  = E_klip;
    detalji.E_konv_MWh  = E_konv;
    detalji.n_god       = n_god;

    detalji.performance_ratio = E_ac / max(E_stc, 1e-9);
    detalji.prinos_kWh_kWp    = E_ac * 1000 / P_nom_dc / n_god;

    % Kaskada gubitaka u odnosu na E_stc [%]
    detalji.gub_huld_pct   = (E_stc - E_bruto) / max(E_stc, 1e-9) * 100;
    detalji.gub_ostali_pct = (E_bruto - E_dc)  / max(E_stc, 1e-9) * 100;
    detalji.gub_klip_pct   = E_klip / max(E_stc, 1e-9) * 100;
    detalji.gub_konv_pct   = E_konv / max(E_stc, 1e-9) * 100;
    detalji.gub_star_pct   = (1 - (1 - deg_god)^n_god) * 100;
    detalji.soiling_gub_pct = (1 - mean(f_soiling)) * 100;

    detalji.T_cell_max = max(T_cell);
    detalji.T_cell_avg = mean(T_cell(dan_aktivan));
    detalji.sati_prod_god = round(sum(P_ac_kW > 0) / n_god);
    detalji.sati_klip_god = round(sum(gub_klip > 1e-6) / n_god);

    % Kontrola zatvaranja bilance
    detalji.bilanca_rezidual = E_dc - (E_ac + E_klip + E_konv);

    fprintf(['[PV] %.1f kWp_dc / %.1f kW_ac | prinos %.0f kWh/kWp/god | PR %.3f | ' ...
             'klipanje %.1f %% (%d h/god) | pretvorba %.1f %%\n'], ...
            P_nom_dc, P_nom_ac, detalji.prinos_kWh_kWp, detalji.performance_ratio, ...
            detalji.gub_klip_pct, detalji.sati_klip_god, detalji.gub_konv_pct);
end

% ====================================================================
function val = getparam(s, ime, zadano)
    if isstruct(s) && isfield(s, ime), val = s.(ime); else, val = zadano; end
end
