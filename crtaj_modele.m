function figs = crtaj_modele(opcije)
% CRTAJ_MODELE - Graficki prikazi koji ilustriraju same modele
%
% Za razliku od prikaza rezultata simulacije, ove slike prikazuju
% karakteristike ugradenih modela (krivulju ucinkovitosti invertera,
% arhetipske profile potrosnje, karakteristiku napona otvorenog kruga,
% faktore gubitaka fotonaponskog sustava). Koriste se u poglavlju s
% teorijskom podlogom.
%
% ULAZ:
%   opcije.spremi_slike : spremi u ../slike (zadano true)
%   opcije.mapa_slika   : odredisna mapa
%
% IZLAZ:
%   figs : vektor rukovatelja figurama

    if nargin < 1, opcije = struct(); end
    spremi = getparam(opcije, 'spremi_slike', true);
    mapa   = getparam(opcije, 'mapa_slika', fullfile('..','slike'));

    [PV, ZGRADA, BAT, ~, ~] = korisnicko_sucelje();

    bb = [0.15 0.40 0.80];  bz = [0.20 0.60 0.25];
    br = [0.80 0.10 0.10];  bo = [0.95 0.70 0.10];
    figs = gobjects(0);

    %% ================================================================
    %% SLIKA A: Krivulja ucinkovitosti invertera
    %% ================================================================
    f = figure('Name','Ucinkovitost invertera','NumberTitle','off', ...
               'Position',[60 60 1000 420]);
    figs(end+1) = f;

    a = 0.0040;  b = 0.0096;  c = 0.0160;
    p_iz = linspace(0.001, 1, 500)';
    p_ul = p_iz + a + b*p_iz + c*p_iz.^2;
    eta  = p_iz ./ p_ul;

    subplot(1,2,1);
    plot(100*p_iz, 100*eta, '-', 'Color',bb, 'LineWidth',2); hold on;
    [eta_max, imax] = max(eta);
    plot(100*p_iz(imax), 100*eta_max, 'o', 'Color',br, 'MarkerFaceColor',br, ...
         'MarkerSize',7);
    text(100*p_iz(imax)+3, 100*eta_max-4.0, ...
         strrep(sprintf('\\eta_{max} = %.2f %% pri %.0f %%', ...
                        100*eta_max, 100*p_iz(imax)), '.', ','), ...
         'VerticalAlignment','top');
    % Europska ucinkovitost (tezinski faktori prema EN 50530)
    w = [0.03 0.06 0.13 0.10 0.48 0.20];  pp = [0.05 0.10 0.20 0.30 0.50 1.00];
    ee = pp ./ (pp + a + b*pp + c*pp.^2);
    eta_eu = sum(w .* ee);
    yline(100*eta_eu, '--', 'Color',bz, 'LineWidth',1.4, ...
          'Label',strrep(sprintf('europska učinkovitost %.2f %%', ...
                                 100*eta_eu), '.', ','), ...
          'LabelHorizontalAlignment','right', ...
          'LabelVerticalAlignment','bottom');
    xlabel('Relativna izlazna snaga p_{iz} [%]');
    ylabel('Učinkovitost \eta_{inv} [%]');
    title('(a) Krivulja učinkovitosti invertera');
    grid on; ylim([80 100]); xlim([0 100]);

    subplot(1,2,2);
    gub_a = a * ones(size(p_iz));
    gub_b = b * p_iz;
    gub_c = c * p_iz.^2;
    area(100*p_iz, 100*[gub_a, gub_b, gub_c], 'EdgeColor','none');
    colormap(gca, [bo; bb; br]);
    xlabel('Relativna izlazna snaga p_{iz} [%]');
    ylabel('Gubici [% nazivne snage]');
    title('(b) Rastav gubitaka invertera');
    legend({'vlastita potrošnja (a)','pad napona (b\cdotp)','omski (c\cdotp^2)'}, ...
           'Location','northwest','Box','off');
    grid on; xlim([0 100]);

    %% ================================================================
    %% SLIKA B: Arhetipski profili potrosnje
    %% ================================================================
    f = figure('Name','Profili potrosnje','NumberTitle','off', ...
               'Position',[60 60 1000 420]);
    figs(end+1) = f;

    % Isti profili kao u model_potrosaca_nko
    prof_rdn = [ ...
        0.024, 0.019, 0.017, 0.016, 0.018, 0.030, 0.055, 0.080, 0.070, 0.038, 0.030, 0.028, ...
        0.026, 0.026, 0.030, 0.040, 0.058, 0.082, 0.098, 0.105, 0.088, 0.065, 0.042, 0.025; ...
        0.026, 0.021, 0.018, 0.017, 0.019, 0.028, 0.050, 0.075, 0.072, 0.045, 0.038, 0.040, ...
        0.045, 0.042, 0.045, 0.055, 0.068, 0.085, 0.092, 0.090, 0.072, 0.055, 0.038, 0.024; ...
        0.028, 0.022, 0.019, 0.018, 0.019, 0.026, 0.040, 0.055, 0.062, 0.058, 0.055, 0.062, ...
        0.070, 0.060, 0.050, 0.048, 0.055, 0.068, 0.072, 0.065, 0.050, 0.038, 0.030, 0.030; ...
        0.038, 0.030, 0.024, 0.020, 0.018, 0.020, 0.030, 0.045, 0.052, 0.040, 0.030, 0.028, ...
        0.028, 0.028, 0.030, 0.035, 0.045, 0.060, 0.072, 0.085, 0.092, 0.080, 0.062, 0.038];
    prof_rdn = prof_rdn ./ sum(prof_rdn, 2);
    nazivi = {'zaposleni par','obitelj s djecom','stariji članovi','samac'};

    subplot(1,2,1);
    plot(0:23, 100*prof_rdn', 'LineWidth',1.7);
    xlabel('Sat u danu'); ylabel('Udio dnevne potrošnje [%]');
    title('(a) Arhetipski dnevni profili (radni dan)');
    legend(nazivi, 'Location','northwest','Box','off');
    grid on; xlim([0 23]);

    subplot(1,2,2);
    % Agregat zgrade s pomakom faze, kako ga gradi model
    rng(ZGRADA.sjeme_rng, 'twister');
    N = ZGRADA.broj_stanova;
    arh = mod(0:N-1, 4) + 1;  arh = arh(randperm(N));
    pomak = round((rand(1,N)*2 - 1) * ZGRADA.pomak_faze_h);
    mu = -0.5*log(1 + ZGRADA.sigma_stan^2);
    sg = sqrt(log(1 + ZGRADA.sigma_stan^2));
    w_st = exp(mu + sg*randn(1,N));  w_st = w_st / mean(w_st);

    agg = zeros(1,24);
    for j = 1:N
        idx = mod((0:23) - pomak(j), 24) + 1;
        agg = agg + w_st(j) * prof_rdn(arh(j), idx);
    end
    agg = agg / sum(agg);
    prosjek_bez_pomaka = mean(prof_rdn, 1);

    plot(0:23, 100*prosjek_bez_pomaka, '--', 'Color',br, 'LineWidth',1.8); hold on;
    plot(0:23, 100*agg, '-', 'Color',bb, 'LineWidth',2.2);
    xlabel('Sat u danu'); ylabel('Udio dnevne potrošnje [%]');
    title(sprintf('(b) Agregat %d stanova (učinak pomaka faze)', N));
    legend({'prosjek arhetipova bez pomaka','agregat s pomakom faze'}, ...
           'Location','northwest','Box','off');
    grid on; xlim([0 23]);

    %% ================================================================
    %% SLIKA C: Karakteristike baterijskog spremnika
    %% ================================================================
    f = figure('Name','Karakteristike spremnika','NumberTitle','off', ...
               'Position',[60 60 1000 420]);
    figs(end+1) = f;

    ocv_soc = [0.00, 0.02, 0.05, 0.10, 0.15, 0.20, 0.30, 0.40, ...
               0.50, 0.60, 0.70, 0.80, 0.85, 0.90, 0.95, 1.00];
    ocv_rel = [0.820, 0.870, 0.912, 0.941, 0.958, 0.965, 0.970, 0.972, ...
               0.974, 0.975, 0.977, 0.980, 0.985, 0.992, 1.004, 1.020];
    soc = linspace(0,1,400);
    V = interp1(ocv_soc, ocv_rel, soc, 'pchip') * BAT.V_nom_V;

    subplot(1,2,1);
    plot(100*soc, V, '-', 'Color',bb, 'LineWidth',2); hold on;
    xr = [100*BAT.SoC_min 100*BAT.SoC_max];
    yl = ylim;
    patch([xr(1) xr(2) xr(2) xr(1)], [yl(1) yl(1) yl(2) yl(2)], bz, ...
          'FaceAlpha',0.12, 'EdgeColor','none');
    plot(100*soc, V, '-', 'Color',bb, 'LineWidth',2);
    text(mean(xr), yl(1)+0.08*diff(yl), 'radno područje', ...
         'HorizontalAlignment','center','Color',bz*0.7,'FontWeight','bold');
    xlabel('Stanje napunjenosti SoC [%]');
    ylabel('Napon otvorenog kruga V_{ocv} [V]');
    title('(a) Karakteristika napona LiFePO_4 spremnika');
    grid on; xlim([0 100]);

    subplot(1,2,2);
    T = linspace(-10, 45, 300);
    R0 = BAT.R0_ref_ohm * (BAT.kap_ref_kWh / BAT.kapacitet_kWh);
    fT = max(0.5, min(3.0, exp(0.04*(25 - T))));
    plot(T, 1000*R0*fT, '-', 'Color',br, 'LineWidth',2); hold on;
    for soh = [0.8 0.6]
        plot(T, 1000*R0*fT*(1 + 0.6*(1-soh)), '--', 'LineWidth',1.3);
    end
    xlabel('Temperatura spremnika [\circC]');
    ylabel('Efektivni otpor R_{eff} [m\Omega]');
    title('(b) Otpor prema temperaturi i stanju zdravlja');
    legend({'SoH = 100 %','SoH = 80 %','SoH = 60 %'}, ...
           'Location','northeast','Box','off');
    grid on;

    %% ================================================================
    %% SLIKA D: Faktori gubitaka fotonaponskog sustava
    %% ================================================================
    f = figure('Name','Faktori gubitaka PV','NumberTitle','off', ...
               'Position',[60 60 1000 420]);
    figs(end+1) = f;

    subplot(1,2,1);
    doy = 1:365;
    f_soil = min(1.0, 0.97 - 0.04*cos(2*pi*(doy-15)/365));
    plot(doy, 100*f_soil, '-', 'Color',bo, 'LineWidth',2);
    yline(100*mean(f_soil), '--', 'Color',[0.4 0.4 0.4], ...
          'Label',{'godišnji','prosjek', ...
                   strrep(sprintf('%.1f %%', 100*mean(f_soil)), '.', ',')}, ...
          'LabelHorizontalAlignment','center', ...
          'LabelVerticalAlignment','bottom');
    xlabel('Dan u godini'); ylabel('Faktor zaprljanja f_{zap} [%]');
    title('(a) Sezonski model zaprljanja panela');
    grid on; xlim([1 365]); ylim([91 101]);

    subplot(1,2,2);
    % Relativna ucinkovitost prema modelu relativne ucinkovitosti
    k = [-0.017237 -0.040465 -0.004702 0.000149 0.000170 0.000005];
    G = linspace(50, 1200, 300);
    hold on;
    for Tc = [10 25 40 55]
        Gp = G/1000;  Tp = Tc - 25;  L = log(Gp);
        er = 1 + k(1)*L + k(2)*L.^2 + k(3)*Tp + k(4)*Tp*L + k(5)*Tp*L.^2 + k(6)*Tp^2;
        plot(G, 100*max(0,er), 'LineWidth',1.8, ...
             'DisplayName',sprintf('T_c = %d \\circC', Tc));
    end
    yline(100, 'k:', 'DisplayName','referentna razina pri STC');
    xlabel('Iradijancija G(i) [W/m^2]');
    ylabel('Relativna učinkovitost \eta_{rel} [%]');
    title('(b) Model relativne učinkovitosti');
    legend('Location','southeast','Box','off');
    grid on; xlim([50 1200]);

    %% ================================================================
    if spremi
        if ~exist(mapa, 'dir'), mkdir(mapa); end
        imena = {'mod_inverter','mod_profili_potrosnje','mod_baterija','mod_pv_gubici'};
        for i = 1:min(numel(figs), numel(imena))
            exportgraphics(figs(i), fullfile(mapa, ['sim_' imena{i} '.pdf']), ...
                           'ContentType','vector', 'Resolution',300);
        end
        fprintf('[CrtajModele] Spremljeno %d slika u mapu: %s\n', ...
                min(numel(figs), numel(imena)), mapa);
    end
end

% ====================================================================
function val = getparam(s, ime, zadano)
    if isstruct(s) && isfield(s, ime), val = s.(ime); else, val = zadano; end
end
