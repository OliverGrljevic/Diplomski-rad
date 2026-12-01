function baterija = model_baterije(P_zahtjev_kW, time, params)
% MODEL_BATERIJE - Fizikalni model LiFePO4 baterijskog sustava
%
% Naponski model je Rint (ekvivalentni strujni krug s naponskim izvorom
% OCV i serijskim unutarnjim otporom). Ucinkovitost se NE zadaje kao
% konstanta, nego se izvodi iz unutarnjeg otpora:
%
%   punjenje    : eta_ohm = V_OCV / (V_OCV + I*R_eff)
%   praznjenje  : eta_ohm = (V_OCV - I*R_eff) / V_OCV
%
% Time su naponski model, omski gubici i toplinski model izvedeni iz
% istoga mehanizma, pa su medjusobno konzistentni. Ukupna ucinkovitost
% po smjeru dodatno sadrzi ucinkovitost dvosmjernog pretvaraca:
%
%   eta = eta_konverter * eta_ohm
%
% Pri vremenskom koraku od jednog sata prijelazni procesi u bateriji
% (vremenske konstante reda 10-100 s) vec su u stacionarnom stanju, pa
% model s RC parovima ne bi dao dodatnu informaciju. Zato je odabran
% Rint model, cime se izbjegava i nekonzistentnost izmedju naponskog
% modela i energetske bilance.
%
% Implementira:
%   - OCV krivulju LiFePO4 (interpolacijska tablica)
%   - omske gubitke i ucinkovitost izvedene iz R_eff(SoH, T)
%   - toplinski model: RC toplinska mreza s Jouleovim izvorom
%   - CC-CV punjenje (taper pri visokom SoC)
%   - aditivnu degradaciju: ciklicka + kalendarska (sqrt(t))
%   - samopraznjenje (Arrhenius, Q10 = 2)
%   - BMS zastitu: granice SoC, temperaturna zastita, zabrana punjenja na hladnom
%   - zamjenu baterije kada SoH padne na SoH_min (ili po isteku vijek_max_god)
%
% ULAZI:
%   P_zahtjev_kW : [N x 1] zahtjev snage na AC strani [kW]: + punjenje, - praznjenje
%   time         : [N x 1] datetime (satni korak)
%   params       : struct s parametrima (svi imaju zadane vrijednosti)
%
% IZLAZ:
%   baterija : struct s vremenskim nizovima stanja i zbirnim pokazateljima
%              (P_stvarna_kW je snaga na AC strani, + punjenje, - praznjenje)

    if nargin < 3 || isempty(params), params = struct(); end

    %% =====================================================
    %% PARAMETRI
    %% =====================================================
    kap   = getparam(params, 'kapacitet_kWh', 20.0);
    P_max = getparam(params, 'P_max_kW',      10.0);
    C_max = getparam(params, 'C_rate_max',     0.5);

    SoC_min = getparam(params, 'SoC_min', 0.20);
    SoC_max = getparam(params, 'SoC_max', 0.80);
    SoC_poc = getparam(params, 'SoC_poc', 0.50);

    % --- Elektricni model ---
    V_nom      = getparam(params, 'V_nom_V',       51.2);
    R0_ref     = getparam(params, 'R0_ref_ohm',    0.005);
    kap_ref    = getparam(params, 'kap_ref_kWh',   20.0);
    eta_konv   = getparam(params, 'eta_konverter', 0.975);

    % Otpor se skalira obrnuto s velicinom niza: veci kapacitet znaci vise
    % paralelnih modula, dakle manji ukupni unutarnji otpor.
    R0 = R0_ref * (kap_ref / max(kap, 1e-6));

    % --- Degradacija ---
    deg_cik   = getparam(params, 'deg_po_ciklusu',  6.67e-5);
    k_kal     = getparam(params, 'k_kalendarska',   0.0387);
    SoH_min   = getparam(params, 'SoH_min',         0.60);

    % --- Zamjena ---
    zamjena_ok    = getparam(params, 'zamjena_bat',   false);
    vijek_max_god = getparam(params, 'vijek_max_god', 20);

    % --- Toplinski model ---
    T_amb_ref = getparam(params, 'T_okoline',    20.0);
    Rth       = getparam(params, 'Rth_K_per_kW',  8.0);
    Cth       = getparam(params, 'Cth_kWh_K',     2.5);
    T_max_BMS = getparam(params, 'T_max_BMS',    50.0);
    T_min_BMS = getparam(params, 'T_min_BMS',    -5.0);
    T_pun_min = getparam(params, 'T_pun_min',     0.0);
    T_pun_pun = getparam(params, 'T_pun_puna',    5.0);

    SD_25C_h = getparam(params, 'samopraznjenje_h', 3.5e-5);

    %% =====================================================
    %% OCV KRIVULJA (LiFePO4), unaprijed interpolirana na gustu resetku
    %% =====================================================
    ocv_soc = [0.00, 0.02, 0.05, 0.10, 0.15, 0.20, 0.30, 0.40, ...
               0.50, 0.60, 0.70, 0.80, 0.85, 0.90, 0.95, 1.00];
    ocv_rel = [0.820, 0.870, 0.912, 0.941, 0.958, 0.965, 0.970, 0.972, ...
               0.974, 0.975, 0.977, 0.980, 0.985, 0.992, 1.004, 1.020];

    n_grid   = 1001;
    soc_grid = linspace(0, 1, n_grid);
    ocv_grid = interp1(ocv_soc, ocv_rel, soc_grid, 'pchip') * V_nom;

    %% =====================================================
    %% INICIJALIZACIJA
    %% =====================================================
    P_zahtjev_kW = P_zahtjev_kW(:);
    time = time(:);
    N  = numel(P_zahtjev_kW);
    dt = 1.0;   % [h]

    SoC      = zeros(N,1);  SoH       = zeros(N,1);
    P_stv    = zeros(N,1);  E_bat     = zeros(N,1);
    Gub      = zeros(N,1);  Cik       = zeros(N,1);
    Temp     = zeros(N,1);  eta_tot   = zeros(N,1);
    R_int    = zeros(N,1);  V_ocv_v   = zeros(N,1);
    V_term_v = zeros(N,1);  kap_v     = zeros(N,1);
    I_v      = zeros(N,1);  P_odbij   = zeros(N,1);
    Qkal_v   = zeros(N,1);  Qcik_v    = zeros(N,1);
    Zamj_flag = false(N,1);

    SoC_s    = SoC_poc;
    T_bat    = T_amb_ref;
    cik_tot  = 0.0;
    gub_cum  = 0.0;
    gub_ohm_cum  = 0.0;
    gub_konv_cum = 0.0;
    E_sd_cum = 0.0;
    E_kap_cum = 0.0;
    kap_s_prev = kap;
    E_ac_in  = 0.0;
    E_ac_out = 0.0;
    t0_bat   = time(1);
    E_poc    = SoC_poc * kap;

    doy_vec = day(time, 'dayofyear');

    %% =====================================================
    %% GLAVNA PETLJA
    %% =====================================================
    for i = 1:N

        god_bat = years(time(i) - t0_bat);

        % --- 1. SoH: aditivno blijedjenje (ciklicko + kalendarsko) ---
        Q_kal = k_kal * sqrt(max(god_bat, 0));
        Q_cik = deg_cik * cik_tot;
        SoH_s = max(0, min(1, 1 - Q_kal - Q_cik));
        Qkal_i = Q_kal;  Qcik_i = Q_cik;

        % --- 2. Zamjena baterije po isteku vijeka ---
        if zamjena_ok && i > 1 && (SoH_s <= SoH_min || god_bat >= vijek_max_god)
            cik_tot = 0.0;
            t0_bat  = time(i);
            T_bat   = T_amb_ref;
            SoH_s   = 1.0;
            god_bat = 0.0;
            Qkal_i  = 0.0;
            Qcik_i  = 0.0;
            Zamj_flag(i) = true;
        end

        kap_s = kap * SoH_s;

        % Promjena pohranjene energije zbog promjene kapaciteta (blijedjenje
        % kapaciteta i skok pri zamjeni baterije) - nije energetski tok,
        % nego knjigovodstveni clan u kontroli bilance.
        E_kap_cum  = E_kap_cum + SoC_s * (kap_s - kap_s_prev);
        kap_s_prev = kap_s;

        % --- 3. Temperatura okoline (sezonski) ---
        T_amb = T_amb_ref + 8 * sin(2*pi*(doy_vec(i) - 80)/365);

        % --- 4. Samopraznjenje (Arrhenius, Q10 = 2) ---
        dSoC_SD = -SD_25C_h * SoC_s * 2^((T_bat - 25)/10) * dt;
        E_sd_cum = E_sd_cum + (-dSoC_SD) * kap_s;

        % --- 5. BMS zastita ---
        BMS_ok = (T_bat >= T_min_BMS) && (T_bat <= T_max_BMS);
        % Punjenje na niskoj temperaturi: linearno smanjenje do zabrane
        f_pun_T = max(0, min(1, (T_bat - T_pun_min) / max(T_pun_pun - T_pun_min, 1e-6)));

        % --- 6. Unutarnji otpor (SoH i temperatura) ---
        f_R_SoH = 1 + 0.6 * (1 - SoH_s);
        f_R_T   = max(0.5, min(3.0, exp(0.04 * (25 - T_bat))));
        R_eff   = R0 * f_R_SoH * f_R_T;

        % --- 7. OCV ---
        idx_ocv = min(n_grid, max(1, round(SoC_s * (n_grid - 1)) + 1));
        V_OCV   = ocv_grid(idx_ocv);

        % --- 8. Granice snage ---
        P_max_eff = min(P_max, C_max * kap_s);

        % --- 9. Energetska logika ---
        P_req     = P_zahtjev_kW(i);
        dSoC_bat  = 0;
        P_odbij_i = 0;
        P_ac_i    = 0;
        I_i       = 0;
        V_term_i  = V_OCV;
        eta_i     = 0;

        if ~BMS_ok
            P_odbij_i = P_req;

        elseif P_req > 0
            % ---------- PUNJENJE ----------
            E_slob = (SoC_max - SoC_s) * kap_s;
            P_dop  = P_max_eff * f_pun_T;

            if E_slob < 1e-4 || P_dop < 1e-6
                P_odbij_i = P_req;
            else
                % CC-CV taper pri visokom SoC
                if SoC_s >= 0.80
                    f_tap = max(0.05, (SoC_max - SoC_s) / max(SoC_max - 0.80, 1e-6));
                else
                    f_tap = 1.0;
                end
                P_ac_i = min(P_req, P_dop * f_tap);

                % AC -> DC na stezaljkama baterije
                P_dc_W = P_ac_i * 1000 * eta_konv;

                % Rjesenje I iz  P_dc = I*V_OCV + I^2*R_eff
                I_i = (-V_OCV + sqrt(V_OCV^2 + 4*R_eff*P_dc_W)) / (2*R_eff);
                P_cell_W = I_i * V_OCV;                 % snaga koja ulazi u pohranu
                E_pohranjeno = P_cell_W * dt / 1000;    % [kWh]

                % Ogranicenje slobodnim kapacitetom
                if E_pohranjeno > E_slob
                    f_skal = E_slob / E_pohranjeno;
                    P_ac_i = P_ac_i * f_skal;
                    P_dc_W = P_ac_i * 1000 * eta_konv;
                    I_i = (-V_OCV + sqrt(V_OCV^2 + 4*R_eff*P_dc_W)) / (2*R_eff);
                    P_cell_W = I_i * V_OCV;
                    E_pohranjeno = P_cell_W * dt / 1000;
                end

                dSoC_bat = E_pohranjeno / kap_s;
                V_term_i = V_OCV + I_i * R_eff;
                eta_i    = E_pohranjeno / max(P_ac_i * dt, 1e-12);

                g_konv = P_ac_i * dt * (1 - eta_konv);
                g_ohm  = (I_i^2 * R_eff) * dt / 1000;
                gub_konv_cum = gub_konv_cum + g_konv;
                gub_ohm_cum  = gub_ohm_cum  + g_ohm;
                gub_cum      = gub_cum + g_konv + g_ohm;
                E_ac_in      = E_ac_in + P_ac_i * dt;

                Cr   = P_ac_i / max(kap_s, 1e-6);
                f_Cr = 1 + max(0, Cr/C_max - 1);
                cik_tot = cik_tot + (dSoC_bat/2) * f_Cr;

                P_odbij_i = max(0, P_req - P_ac_i);
            end

        elseif P_req < 0
            % ---------- PRAZNJENJE ----------
            E_dost = (SoC_s - SoC_min) * kap_s;

            if E_dost < 1e-4
                P_odbij_i = P_req;
            else
                if SoC_s <= 0.20
                    f_tap = max(0.05, (SoC_s - SoC_min) / max(0.20 - SoC_min, 1e-6));
                else
                    f_tap = 1.0;
                end
                P_ac_zah = min(abs(P_req), P_max_eff * f_tap);

                % Gornja granica prijenosa snage kroz unutarnji otpor
                P_dc_max_W = 0.80 * V_OCV^2 / (4 * R_eff);
                P_dc_W = min(P_ac_zah * 1000 / eta_konv, P_dc_max_W);

                % Rjesenje I iz  P_dc = I*V_OCV - I^2*R_eff  (donji korijen)
                I_i = (V_OCV - sqrt(max(0, V_OCV^2 - 4*R_eff*P_dc_W))) / (2*R_eff);
                P_cell_W = I_i * V_OCV;                 % snaga uzeta iz pohrane
                E_izvuceno = P_cell_W * dt / 1000;      % [kWh]

                % Ogranicenje dostupnom energijom
                if E_izvuceno > E_dost
                    f_skal = E_dost / E_izvuceno;
                    P_dc_W = P_dc_W * f_skal;
                    I_i = (V_OCV - sqrt(max(0, V_OCV^2 - 4*R_eff*P_dc_W))) / (2*R_eff);
                    P_cell_W = I_i * V_OCV;
                    E_izvuceno = P_cell_W * dt / 1000;
                end

                P_ac_i   = -(P_dc_W / 1000) * eta_konv;    % negativno = predaja
                dSoC_bat = -E_izvuceno / kap_s;
                V_term_i = V_OCV - I_i * R_eff;
                eta_i    = abs(P_ac_i * dt) / max(E_izvuceno, 1e-12);

                g_ohm  = (I_i^2 * R_eff) * dt / 1000;
                g_konv = (P_dc_W / 1000) * dt * (1 - eta_konv);
                gub_konv_cum = gub_konv_cum + g_konv;
                gub_ohm_cum  = gub_ohm_cum  + g_ohm;
                gub_cum      = gub_cum + g_konv + g_ohm;
                E_ac_out     = E_ac_out + abs(P_ac_i) * dt;

                Cr   = abs(P_ac_i) / max(kap_s, 1e-6);
                f_Cr = 1 + max(0, Cr/C_max - 1);
                cik_tot = cik_tot + (abs(dSoC_bat)/2) * f_Cr;

                I_i = -I_i;    % predznak struje: praznjenje negativno
                P_odbij_i = min(0, P_req - P_ac_i);
            end
        end

        % --- 10. Azuriranje SoC ---
        SoC_novi = max(0, min(1, SoC_s + dSoC_bat + dSoC_SD));

        % --- 11. Toplinski model (Jouleov izvor u celijama) ---
        P_joule = (I_i^2 * R_eff) / 1000;                       % [kW]
        dT      = (P_joule - (T_bat - T_amb)/Rth) / Cth;        % [K/h]
        T_bat   = max(-20, min(70, T_bat + dT*dt));

        % --- 12. Pohrana stanja ---
        SoC(i)      = SoC_novi;
        SoH(i)      = SoH_s;
        P_stv(i)    = P_ac_i;
        E_bat(i)    = SoC_novi * kap_s;
        Gub(i)      = gub_cum;
        Cik(i)      = cik_tot;
        Temp(i)     = T_bat;
        eta_tot(i)  = eta_i;
        R_int(i)    = R_eff;
        V_ocv_v(i)  = V_OCV;
        V_term_v(i) = V_term_i;
        kap_v(i)    = kap_s;
        I_v(i)      = I_i;
        P_odbij(i)  = P_odbij_i;
        Qkal_v(i)   = Qkal_i;
        Qcik_v(i)   = Qcik_i;

        SoC_s = SoC_novi;
    end

    %% =====================================================
    %% PAKIRANJE IZLAZA
    %% =====================================================
    baterija.SoC            = SoC;
    baterija.SoH            = SoH;
    baterija.P_stvarna_kW   = P_stv;
    baterija.E_u_bateriji   = E_bat;
    baterija.gubici_kWh     = Gub;
    baterija.ciklusi        = Cik;
    baterija.Temperatura    = Temp;
    baterija.eta_trenutna   = eta_tot;
    baterija.R_unutarnji    = R_int;
    baterija.napon_OCV      = V_ocv_v;
    baterija.napon_terminal = V_term_v;
    baterija.struja_A       = I_v;
    baterija.kapacitet_kWh  = kap_v;
    baterija.P_odbijena_kW  = P_odbij;
    baterija.Q_kalendarska  = Qkal_v;
    baterija.Q_ciklicka     = Qcik_v;
    baterija.zamjena_flag   = Zamj_flag;
    baterija.n_zamjena      = sum(Zamj_flag);
    baterija.R0_ohm         = R0;

    % Godine u kojima je baterija zamijenjena (1 = prva godina analize)
    idx_zm = find(Zamj_flag);
    baterija.godine_zamjene = unique(floor(years(time(idx_zm) - time(1))) + 1)';
    if isempty(baterija.godine_zamjene), baterija.godine_zamjene = []; end

    % Ostvareni vijek pojedine baterije [god]
    granice = [1; idx_zm; N];
    vijeci  = years(time(granice(2:end)) - time(granice(1:end-1)));
    baterija.vijek_ostvareni_god = vijeci(:)';

    %% --- Zbirni pokazatelji ---
    baterija.E_ac_punjenje_kWh   = E_ac_in;
    baterija.E_ac_praznjenje_kWh = E_ac_out;
    baterija.gubici_ohmski_kWh   = gub_ohm_cum;
    baterija.gubici_konv_kWh     = gub_konv_cum;

    RTE = 0;
    if E_ac_in > 0, RTE = E_ac_out / E_ac_in; end
    baterija.RTE = RTE;

    % Kontrola zatvaranja energetske bilance:
    % ulaz - izlaz = gubici + promjena pohranjene energije + samopraznjenje
    dE_pohrana = E_bat(end) - E_poc;
    baterija.bilanca_rezidual = E_ac_in - E_ac_out - gub_cum - E_sd_cum + E_kap_cum - dE_pohrana;
    baterija.E_samopraznjenje_kWh = E_sd_cum;

    fprintf(['[Baterija] %.0f kWh | R0 = %.1f mohm | RTE = %.2f %% | EFC = %.0f | ' ...
             'SoH(kraj) = %.1f %% | zamjena: %dx | vijek: %s god\n'], ...
            kap, R0*1000, 100*RTE, Cik(end), 100*SoH(end), baterija.n_zamjena, ...
            strjoin(compose('%.1f', baterija.vijek_ostvareni_god), ', '));
end

% ====================================================================
function val = getparam(s, ime, zadano)
    if isstruct(s) && isfield(s, ime), val = s.(ime); else, val = zadano; end
end
