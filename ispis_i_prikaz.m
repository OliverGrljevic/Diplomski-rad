function ispis_i_prikaz(S, opcije)
% ISPIS_I_PRIKAZ - Ispis rezultata u konzolu i graficki prikazi
%
% Centralizira prikaz rezultata simulacije. Poziva se na kraju
% GLAVNI_PROGRAM.m, nakon sto su svi izracuni zavrseni.
%
% ULAZI:
%   S       : struct - izlaz pokreni_simulaciju()
%   opcije  : (opcionalno) struct
%               .spremi_slike : true -> spremi figure u mapu ../slike/
%               .mapa_slika   : odredisna mapa (zadano '../slike')
%               .prikazi      : true -> iscrtaj figure (zadano true)

    if nargin < 2, opcije = struct(); end
    spremi     = getparam(opcije, 'spremi_slike', false);
    mapa       = getparam(opcije, 'mapa_slika',   fullfile('..', 'slike'));
    prikazi    = getparam(opcije, 'prikazi',      true);

    data = S.data;      rez = S.rez;        bat = S.baterija;
    pvd  = S.pv_detalji; potd = S.pot_detalji;
    PV   = S.PV;  BAT = S.BAT;  INV = S.INV;  ZGRADA = S.ZGRADA;  EMS = S.EMS;
    n_god = data.n_godina;
    inv   = rez.investicija;

    %% ================================================================
    %% KONZOLNI IZVJESTAJ
    %% ================================================================
    L = @(varargin) fprintf(varargin{:});
    crta  = [repmat('-', 1, 72) newline];
    dvcrta = [repmat('=', 1, 72) newline];

    L(dvcrta);
    L('  SIMULACIJA ENERGETSKOG SUSTAVA VISESTAMBENE ZGRADE\n');
    L(dvcrta);
    L('  Lokacija / podaci      : %s (PVGIS, %s)\n', 'Zagreb', data.godina_raspon);
    L('  Period simulacije      : %d godina (%d sati)\n', n_god, numel(data.time));
    L('  Zgrada                 : %d stanova (%d kat. x %d)\n', ...
      ZGRADA.broj_stanova, ZGRADA.broj_katova, ZGRADA.stanova_po_katu);
    L('  PV sustav              : %.0f m2 | %.1f kWp_dc / %.1f kW_ac (DC/AC %.2f)\n', ...
      PV.povrsina_m2, pvd.P_nom_dc_kW, pvd.P_nom_ac_kW, PV.dc_ac_ratio);
    L('  Baterija               : %.0f kWh / %.1f kW LiFePO4 (SoC %.0f-%.0f %%)\n', ...
      BAT.kapacitet_kWh, BAT.P_max_kW, 100*BAT.SoC_min, 100*BAT.SoC_max);
    L('  Prikljucna snaga       : %.0f kW (faktor istovremenosti %.3f)\n', ...
      EMS.P_prikljucak_max_kW, EMS.f_istovremenosti);
    L(crta);

    %% --- FOTONAPONSKI SUSTAV ---
    L('  FOTONAPONSKI SUSTAV\n');
    L(crta);
    L('  Godisnja AC proizvodnja        %10.0f kWh/god\n', rez.E_pv_ukup/n_god);
    L('  Specificni prinos              %10.0f kWh/kWp/god\n', pvd.prinos_kWh_kWp);
    L('  Omjer iskoristenosti (PR)      %10.3f\n', pvd.performance_ratio);
    L('  Sati s proizvodnjom            %10d h/god\n', pvd.sati_prod_god);
    L('  Max. / prosj. temp. celije     %7.1f / %.1f C\n', pvd.T_cell_max, pvd.T_cell_avg);
    L('\n  Kaskada gubitaka (udio u prinosu pri STC ucinkovitosti):\n');
    L('    osvjetljenje i temperatura   %10.1f %%\n', pvd.gub_huld_pct);
    L('    starenje, zaprljanje, kabeli %10.1f %%\n', pvd.gub_ostali_pct);
    L('    ogranicenje snage invertera  %10.1f %%  (%d h/god)\n', ...
      pvd.gub_klip_pct, pvd.sati_klip_god);
    L('    pretvorba u inverteru        %10.1f %%\n', pvd.gub_konv_pct);
    L(crta);

    %% --- POTROSNJA ---
    L('  POTROSNJA ZGRADE\n');
    L(crta);
    L('  Godisnja potrosnja             %10.0f kWh/god\n', rez.E_pot_ukup/n_god);
    L('  Po stanu                       %10.0f kWh/god  (zadano %.0f)\n', ...
      potd.kWh_stan, ZGRADA.kWh_stan_god);
    L('  Faktor kalibracije modela      %10.3f\n', potd.f_kalibracije);
    L('  Vrsna snaga zgrade             %10.1f kW  (%.2f kW/stan)\n', ...
      potd.max_kW, potd.max_kW/ZGRADA.broj_stanova);
    L('  Arhetipovi stanova             %s\n', strjoin(potd.imena_arhetipova, ', '));
    L(crta);

    %% --- BATERIJA ---
    L('  BATERIJSKI SUSTAV\n');
    L(crta);
    L('  Unutarnji otpor (25 C, nova)   %10.1f mohm\n', bat.R0_ohm*1000);
    L('  Ucinkovitost ciklusa (RTE)     %10.2f %%\n', 100*bat.RTE);
    L('  Energija u / iz baterije       %7.0f / %.0f kWh/god\n', ...
      bat.E_ac_punjenje_kWh/n_god, bat.E_ac_praznjenje_kWh/n_god);
    L('  Gubici: omski / pretvorba      %7.0f / %.0f kWh/god\n', ...
      bat.gubici_ohmski_kWh/n_god, bat.gubici_konv_kWh/n_god);
    L('  Samopraznjenje                 %10.0f kWh/god\n', bat.E_samopraznjenje_kWh/n_god);
    if ~isempty(bat.vijek_ostvareni_god)
        L('  Ostvareni vijek baterija       %s god\n', ...
          strjoin(compose('%.1f', bat.vijek_ostvareni_god), ' / '));
    end
    L('  Ekviv. puni ciklusi (EFC)      %10.0f  (%.0f/god)\n', ...
      bat.ciklusi(end), bat.ciklusi(end)/max(bat.vijek_ostvareni_god(end), 1e-6));
    L('  Zamjena baterije               %10d x  %s\n', bat.n_zamjena, ...
      zagrade_godine(bat.godine_zamjene));
    L('  SoH na kraju simulacije        %10.1f %%  (kapacitet %.1f kWh)\n', ...
      100*bat.SoH(end), bat.kapacitet_kWh(end));
    L('  Min. / max. SoC                %7.1f / %.1f %%\n', ...
      100*min(bat.SoC), 100*max(bat.SoC));
    L('  Max. temperatura / struja      %7.1f C / %.0f A\n', ...
      max(bat.Temperatura), max(abs(bat.struja_A)));
    L('  Neostvareni zahtjev EMS-a      %10.0f kWh/god  (baterija zasicena)\n', ...
      sum(abs(bat.P_odbijena_kW))/n_god);
    L(crta);

    %% --- ENERGETSKA BILANCA ---
    L('  ENERGETSKA BILANCA (godisnji prosjek)\n');
    L(crta);
    L('  PV proizvodnja (AC)            %10.0f kWh\n', rez.E_pv_ukup/n_god);
    L('  Potrosnja zgrade               %10.0f kWh\n', rez.E_pot_ukup/n_god);
    L('  Predano u mrezu                %10.0f kWh\n', rez.E_pv_prodano/n_god);
    L('  Preuzeto iz mreze              %10.0f kWh\n', rez.E_iz_mreze/n_god);
    L('  Gubici baterije                %10.0f kWh\n', rez.E_bat_gubici/n_god);
    L('\n  Samodostatnost                 %10.1f %%\n', rez.self_suff);
    L('  Samopotrosnja PV-a             %10.1f %%\n', rez.self_consump);
    L('    (scenarij samo PV: %.1f %% / %.1f %%)\n', rez.pv.self_suff, rez.pv.self_consump);
    if S.bilanca.E_nepokriveno_kWh > 0 || S.bilanca.E_odbacena_kWh > 0
        L('  Ogranicenje prikljucka: nepokriveno %.0f kWh, odbaceno %.0f kWh (%.1f %% PV-a)\n', ...
          S.bilanca.E_nepokriveno_kWh/n_god, S.bilanca.E_odbacena_kWh/n_god, ...
          rez.udio_odbaceno);
    else
        L('  Ogranicenje prikljucka nije aktivno (raspon %.1f do %.1f kW)\n', ...
          S.bilanca.P_bruto_min_kW, S.bilanca.P_bruto_max_kW);
    end
    L('  Kontrola bilance (rezidual)    %10.2e kWh\n', S.bilanca.rezidual_kWh);
    L(crta);

    %% --- INVESTICIJA ---
    L('  INVESTICIJA I FINANCIJSKI PARAMETRI\n');
    L(crta);
    L('  PV sustav      %6.1f kWp x %4.0f EUR/kWp = %9.0f EUR\n', ...
      inv.pv_kWp, inv.cijena_pv_kWp, inv.pv);
    L('  Baterija       %6.1f kWh x %4.0f EUR/kWh = %9.0f EUR\n', ...
      inv.bat_kWh, inv.cijena_bat_kWh, inv.baterija);
    L('  Montaza i projektiranje (%2.0f %%)%13s= %9.0f EUR\n', ...
      100*INV.udio_montaze, '', inv.montaza);
    L('  Investicija: samo PV / PV + baterija  = %9.0f / %.0f EUR\n', ...
      inv.pv_samo, inv.ukupno);
    L('\n  Diskontna stopa (nominalna)    %10.1f %%\n', 100*INV.diskontna_stopa);
    L('  Rast cijene kupnje / prodaje   %7.1f / %.1f %%/god\n', ...
      100*INV.rast_cijene_kupnja, 100*INV.rast_cijene_prodaja);
    L('  Implicitna realna disk. stopa  %10.1f %%\n', ...
      100*((1+INV.diskontna_stopa)/(1+INV.rast_cijene_kupnja) - 1));
    L('  Degradacija PV panela          %10.1f %%/god\n', 100*PV.deg_godisnje);
    L('  Odrzavanje PV / baterija       %7.1f / %.1f %% inv./god\n', ...
      100*INV.odrzavanje_pv, 100*INV.odrzavanje_bat);
    L('  Pad cijene baterija            %10.1f %%/god\n', 100*INV.pad_cijene_bat);
    L('  Period analize                 %10d god\n', rez.n_god_analiza);
    if rez.n_sim_use >= rez.n_god_analiza
        L('  Podatkovna osnova: %d god. simulacije (bez ekstrapolacije)\n', rez.n_sim_use);
    else
        L('  Podatkovna osnova: %d god. sim. + %d god. ekstrapolacije\n', ...
          rez.n_sim_use, rez.n_god_analiza - rez.n_sim_use);
    end
    L(crta);

    %% --- KLJUCNI POKAZATELJI ---
    L('  KLJUCNI POKAZATELJI%22s%16s\n', 'samo PV', 'PV + baterija');
    L(crta);
    L('  Godisnja usteda, god. 1      %12.0f %15.0f EUR\n', rez.pv.ustede(1), rez.ustede(1));
    L('  Godisnja usteda, god. %-2d     %12.0f %15.0f EUR\n', ...
      rez.n_god_analiza, rez.pv.ustede(end), rez.ustede(end));
    L('  Period povrata               %12.1f %15.1f god\n', rez.pv.pp, rez.pp);
    L('  Diskontirani period povrata  %12.1f %15.1f god\n', rez.pv.dpp, rez.dpp);
    L('  NPV (%d god)                  %12.0f %15.0f EUR\n', ...
      rez.n_god_analiza, rez.pv.npv, rez.npv);
    if ~isnan(rez.pv.irr) && ~isnan(rez.irr)
        L('  IRR                          %12.1f %15.1f %%\n', 100*rez.pv.irr, 100*rez.irr);
    end
    L('  LCOE                         %12.4f %15.4f EUR/kWh\n', rez.lcoe_pv, rez.lcoe_pv_bat);
    L('\n  Svedena cijena energije iz mreze: %.4f EUR/kWh\n', ...
      rez.cijena_mreze_nivelirana);
    L('  Prosjecna tarifa u 1. godini:        %.4f EUR/kWh\n', rez.cijena_kupnja_god1);
    L('  Odnos LCOE (samo PV) / cijena mreze: %.2f\n', ...
      rez.lcoe_pv / max(rez.cijena_mreze_nivelirana, 1e-9));
    L(crta);

    %% --- MARGINALNA ANALIZA BATERIJE ---
    L('  MARGINALNA ANALIZA BATERIJE\n');
    L(crta);
    L('  Doprinos baterije godisnjoj ustedi   %10.0f EUR/god\n', rez.doprinos_bat);
    L('  Dodatna investicija za bateriju      %10.0f EUR\n', inv.bat_ukupno);
    L('  Sadasnja vrijednost koristi baterije %10.0f EUR\n', rez.bat.korist_sadasnja);
    L('  Marginalni NPV baterije              %+10.0f EUR\n', rez.bat.npv_marginalni);
    L('  Granicna cijena baterije             %10.0f EUR/kWh  (trenutna %.0f)\n', ...
      rez.bat.cijena_granicna_EUR_kWh, INV.cijena_bat_EUR_kWh);
    if rez.bat.isplativa
        L('  >> Baterija povecava NPV sustava.\n');
    else
        L('  >> Baterija SNIZUJE NPV sustava. Pri zadanim tarifama i cijeni\n');
        L('     baterije scenarij sa samim PV sustavom ekonomski je bolji.\n');
    end
    L(crta);

    %% --- GODISNJI PREGLED ---
    L('  GODISNJI NOVCANI TOK (scenarij PV + baterija)\n');
    L(crta);
    L('  God     Usteda   Odrzavanje    Zamjena       Neto    Kum. NPV\n');
    for g = 1:rez.n_god_analiza
        oznaka = '';
        if rez.zamjena(g) > 0, oznaka = '  <- zamjena baterije'; end
        L('  %3d %10.0f %12.0f %10.0f %10.0f %11.0f%s\n', g, rez.ustede(g), ...
          -rez.odrzavanje(g), -rez.zamjena(g), rez.neto(g), rez.kum_pv(g), oznaka);
    end
    L(dvcrta);

    if ~prikazi
        return
    end

    %% ================================================================
    %% PRIPREMA ZA GRAFIKE
    %% ================================================================
    t   = data.time;
    god = year(t);
    g_uniq = unique(god);

    % Reprezentativna godina: medijan godisnje iradijancije
    E_god = accumarray(findgroups(god), data.Gi);
    [~, i_med] = min(abs(E_god - median(E_god)));
    g_rep = g_uniq(i_med);
    m_rep = (god == g_rep);

    boje = struct('pv',[0.95 0.70 0.10], 'pot',[0.80 0.10 0.10], ...
                  'bat',[0.15 0.40 0.80], 'mreza',[0.20 0.60 0.25], ...
                  'siva',[0.45 0.45 0.45]);

    figs = gobjects(0);

    %% ================================================================
    %% SLIKA 1: Mjesecna energetska bilanca (reprezentativna godina)
    %% ================================================================
    f = figure('Name','Mjesecna energetska bilanca','NumberTitle','off', ...
               'Position',[60 60 1000 520]);
    figs(end+1) = f;

    mj_rep = month(t(m_rep));
    pv_r   = S.P_pv_kW(m_rep);
    pot_r  = S.P_pot_kW(m_rep);
    mre_r  = S.P_mreza_kW(m_rep);
    bat_r  = S.baterija.P_stvarna_kW(m_rep);

    E_pv_mj   = accumarray(mj_rep, pv_r,  [12 1]);
    E_pot_mj  = accumarray(mj_rep, pot_r, [12 1]);
    E_kup_mj  = accumarray(mj_rep, max(0,-mre_r), [12 1]);
    E_pro_mj  = accumarray(mj_rep, max(0, mre_r), [12 1]);
    E_bat_mj  = accumarray(mj_rep, max(0,-bat_r), [12 1]);   % iz baterije
    E_dir_mj  = max(0, E_pot_mj - E_kup_mj - E_bat_mj);       % direktno iz PV-a

    subplot(1,2,1);
    hb = bar(1:12, [E_dir_mj, E_bat_mj, E_kup_mj], 'stacked');
    hb(1).FaceColor = boje.pv;  hb(2).FaceColor = boje.bat;  hb(3).FaceColor = boje.pot;
    hold on;
    plot(1:12, E_pv_mj, 'k-o', 'LineWidth',1.6, 'MarkerFaceColor','w');
    xlabel('Mjesec'); ylabel('Energija [kWh]');
    title(sprintf('(a) Pokrivanje potrošnje po mjesecima (%d.)', g_rep));
    legend({'direktno iz PV-a','iz baterije','iz mreže','PV proizvodnja'}, ...
           'Location','northoutside','Orientation','horizontal','Box','off');
    grid on; xlim([0.5 12.5]);

    subplot(1,2,2);
    hb2 = bar(1:12, [E_dir_mj + E_bat_mj, E_pro_mj], 'stacked');
    hb2(1).FaceColor = boje.pv;  hb2(2).FaceColor = boje.mreza;
    xlabel('Mjesec'); ylabel('Energija [kWh]');
    title('(b) Raspolaganje PV proizvodnjom');
    legend({'iskorišteno u zgradi','predano u mrežu'}, ...
           'Location','northoutside','Orientation','horizontal','Box','off');
    grid on; xlim([0.5 12.5]);

    %% ================================================================
    %% SLIKA 2: Tipicni ljetni i zimski tjedan
    %% ================================================================
    f = figure('Name','Tipicni tjedni','NumberTitle','off','Position',[60 60 1100 640]);
    figs(end+1) = f;

    for k = 1:2
        if k == 1
            i0 = find(m_rep & month(t)==7 & day(t)==8 & hour(t)==0, 1);
            naslov = sprintf('(a) Ljetni tjedan (srpanj %d.)', g_rep);
        else
            i0 = find(m_rep & month(t)==1 & day(t)==8 & hour(t)==0, 1);
            naslov = sprintf('(b) Zimski tjedan (siječanj %d.)', g_rep);
        end
        if isempty(i0), continue; end
        idx = i0:min(i0+167, numel(t));

        subplot(2,1,k);
        yyaxis left;
        area(t(idx), S.P_pv_kW(idx), 'FaceColor',boje.pv, 'FaceAlpha',0.45, ...
             'EdgeColor','none'); hold on;
        plot(t(idx), S.P_pot_kW(idx), '-',  'Color',boje.pot,  'LineWidth',1.6);
        plot(t(idx), S.baterija.P_stvarna_kW(idx), '-', 'Color',boje.bat, 'LineWidth',1.3);
        plot(t(idx), S.P_mreza_kW(idx), ':', 'Color',boje.siva, 'LineWidth',1.3);
        yline(0, 'k-', 'LineWidth',0.5);
        ylabel('Snaga [kW]');
        ax = gca; ax.YColor = 'k';

        yyaxis right;
        plot(t(idx), S.baterija.SoC(idx)*100, '-', 'Color',[0.55 0.15 0.6], 'LineWidth',1.8);
        ylabel('SoC [%]'); ylim([0 105]);
        ax = gca; ax.YColor = [0.55 0.15 0.6];

        title(naslov);
        xtickformat('dd.MM.');
        if k == 1
            legend({'PV (AC)','potrošnja','baterija (+pun/-praz)','mreža (+pred/-preuz)','SoC'}, ...
                   'Location','northoutside','Orientation','horizontal','Box','off');
        end
        grid on; xlim([t(idx(1)) t(idx(end))]);
    end

    %% ================================================================
    %% SLIKA 3: Kaskada gubitaka PV sustava
    %% ================================================================
    f = figure('Name','Kaskada gubitaka PV','NumberTitle','off','Position',[60 60 900 500]);
    figs(end+1) = f;

    E0 = pvd.E_stc_MWh / pvd.n_god;
    koraci = [pvd.gub_huld_pct, pvd.gub_ostali_pct, pvd.gub_klip_pct, pvd.gub_konv_pct] ...
             / 100 * E0;
    oznake = {'prinos pri \eta_{STC}', 'osvjetljenje i temp.', ...
              'starenje, zaprljanje, kabeli', 'ograničenje invertera', ...
              'pretvorba', 'AC proizvodnja'};

    razine = [E0, E0 - cumsum(koraci)];   % razine nakon svakog koraka
    w = 0.32;                             % poluširina stupca
    n_k = numel(koraci);

    hold on;
    % Pocetni stupac
    patch([1-w 1+w 1+w 1-w], [0 0 E0 E0], boje.pv, 'EdgeColor','k');
    text(1, E0*1.03, strrep(sprintf('%.1f', E0), '.', ','), 'HorizontalAlignment','center', ...
         'FontWeight','bold');

    % Stupci gubitaka: od razine prije koraka do razine poslije
    for k = 1:n_k
        j  = k + 1;
        yg = razine(k);        % gornja razina
        yd = razine(k+1);      % donja razina
        patch([j-w j+w j+w j-w], [yd yd yg yg], boje.pot, ...
              'FaceAlpha',0.8, 'EdgeColor','k');
        % spojnica s prethodnim stupcem
        plot([j-1+w, j-w], [yg yg], 'k:', 'LineWidth',0.6);
        text(j, yg + E0*0.025, strrep(sprintf('-%.1f', koraci(k)), '.', ','), ...
             'HorizontalAlignment','center','FontWeight','bold','FontSize',8);
    end

    % Zavrsni stupac
    jz = n_k + 2;
    patch([jz-w jz+w jz+w jz-w], [0 0 razine(end) razine(end)], boje.mreza, ...
          'EdgeColor','k');
    plot([jz-1+w, jz-w], [razine(end) razine(end)], 'k:', 'LineWidth',0.6);
    text(jz, razine(end)*1.03, strrep(sprintf('%.1f', razine(end)), '.', ','), ...
         'HorizontalAlignment','center','FontWeight','bold');

    set(gca,'XTick',1:numel(oznake),'XTickLabel',oznake,'XTickLabelRotation',20);
    xlim([0.4 jz+0.6]);
    ylabel('Energija [MWh/god]');
    title(strrep(sprintf('Kaskada gubitaka PV sustava  (PR = %.3f, prinos %.0f kWh/kWp)', ...
                  pvd.performance_ratio, pvd.prinos_kWh_kWp), '.', ','));
    grid on; box on; ylim([0 E0*1.14]);

    %% ================================================================
    %% SLIKA 4: Stanje baterije kroz period analize
    %% ================================================================
    f = figure('Name','Stanje baterije','NumberTitle','off','Position',[60 60 1100 640]);
    figs(end+1) = f;

    subplot(2,2,1);
    yyaxis left;
    plot(t, bat.SoH*100, '-', 'Color',boje.mreza, 'LineWidth',1.6);
    ylabel('SoH [%]'); ylim([55 102]);
    yline(BAT.SoH_min*100, 'r--', 'LineWidth',1, ...
          'Label',sprintf('granica zamjene SoH_{min} = %.0f %%', BAT.SoH_min*100), ...
          'LabelHorizontalAlignment','left', 'LabelVerticalAlignment','bottom');
    ax = gca; ax.YAxis(1).Color = boje.mreza;
    yyaxis right;
    plot(t, bat.kapacitet_kWh, '--', 'Color',boje.bat, 'LineWidth',1.3);
    ylabel('Kapacitet [kWh]');
    ax.YAxis(2).Color = boje.bat;
    title('(a) Degradacija kapaciteta i zamjena'); grid on;

    subplot(2,2,2);
    plot(t, bat.ciklusi, '-', 'Color',[0.5 0 0.5], 'LineWidth',1.6);
    ylabel('Kumulativni EFC');
    title('(b) Ekvivalentni puni ciklusi'); grid on;

    subplot(2,2,3);
    % Krivulja trajanja SoC-a
    soc_sort = sort(bat.SoC*100, 'descend');
    plot(linspace(0,100,numel(soc_sort)), soc_sort, '-', 'Color',boje.bat, 'LineWidth',1.8);
    hold on;
    yline(BAT.SoC_min*100, 'r--', 'Label','SoC_{min}', ...
          'LabelHorizontalAlignment','right', 'LabelVerticalAlignment','bottom');
    yline(BAT.SoC_max*100, 'g--', 'Label','SoC_{max}', ...
          'LabelHorizontalAlignment','right', 'LabelVerticalAlignment','top');
    xlabel('Udio vremena [%]'); ylabel('SoC [%]');
    title('(c) Krivulja trajanja SoC-a'); grid on; ylim([0 100]);

    subplot(2,2,4);
    % Temperatura i unutarnji otpor: prosjek po mjesecu
    mj_all = month(t);
    T_mj   = accumarray(mj_all, bat.Temperatura, [12 1], @mean);
    R_mj   = accumarray(mj_all, bat.R_unutarnji*1000, [12 1], @mean);
    yyaxis left;  plot(1:12, T_mj, '-o', 'Color',boje.pot, 'LineWidth',1.6, ...
                       'MarkerFaceColor','w');
    ylabel('Temperatura [\circC]');
    ax = gca; ax.YAxis(1).Color = boje.pot;
    yyaxis right; plot(1:12, R_mj, '--s', 'Color',boje.bat, 'LineWidth',1.4, ...
                       'MarkerFaceColor','w');
    ylabel('R_{eff} [m\Omega]');
    ax.YAxis(2).Color = boje.bat;
    xlabel('Mjesec'); title('(d) Sezonska temperatura i unutarnji otpor');
    grid on; xlim([0.5 12.5]);

    %% ================================================================
    %% SLIKA 5: Financijski rezultat
    %% ================================================================
    f = figure('Name','Financijska analiza','NumberTitle','off','Position',[60 60 1100 560]);
    figs(end+1) = f;

    subplot(1,2,1);
    g = (1:rez.n_god_analiza)';
    plot(g, rez.pv.kum_pv/1000, '-',  'Color',boje.bat,   'LineWidth',2); hold on;
    plot(g, rez.kum_pv/1000,    '-',  'Color',boje.mreza, 'LineWidth',2);
    yline(0, 'k--', 'LineWidth',0.8);
    if isfinite(rez.pv.dpp), xline(rez.pv.dpp, ':', 'Color',boje.bat); end
    if isfinite(rez.dpp),    xline(rez.dpp,    ':', 'Color',boje.mreza); end
    xlabel('Godina'); ylabel('Kumulativni diskontirani tok [tis. EUR]');
    title('(a) Neto sadašnja vrijednost kroz period analize');
    legend({sprintf('samo PV (NPV %s tis. EUR)', ...
                    strrep(sprintf('%.1f', rez.pv.npv/1000), '.', ',')), ...
            sprintf('PV + baterija (NPV %s tis. EUR)', ...
                    strrep(sprintf('%.1f', rez.npv/1000), '.', ','))}, ...
           'Location','southeast','Box','off');
    grid on;

    subplot(1,2,2);
    hb3 = bar(g, [rez.pv.ustede, rez.ustede - rez.pv.ustede]/1000, 'stacked');
    hb3(1).FaceColor = boje.bat;  hb3(2).FaceColor = boje.mreza;
    hold on;
    plot(g, (rez.odrzavanje + rez.zamjena)/1000, 'k-', 'LineWidth',1.4);
    xlabel('Godina'); ylabel('tis. EUR/god');
    title('(b) Godišnje uštede i troškovi');
    legend({'ušteda od PV-a','dodatak od baterije','održavanje + zamjena'}, ...
           'Location','northwest','Box','off');
    grid on;

    %% ================================================================
    %% SLIKA 6: Prosjecni dnevni profil po sezonama
    %% ================================================================
    f = figure('Name','Dnevni profili','NumberTitle','off','Position',[60 60 1000 480]);
    figs(end+1) = f;

    sezone = {'(a) zima', '(b) proljeće', '(c) ljeto', '(d) jesen'};
    mj_sez = {[12 1 2], [3 4 5], [6 7 8], [9 10 11]};
    for k = 1:4
        subplot(2,2,k);
        m_s = m_rep & ismember(month(t), mj_sez{k});
        h_s = hour(t(m_s)) + 1;
        pv_h  = accumarray(h_s, S.P_pv_kW(m_s),  [24 1], @mean);
        pot_h = accumarray(h_s, S.P_pot_kW(m_s), [24 1], @mean);
        bat_h = accumarray(h_s, S.baterija.P_stvarna_kW(m_s), [24 1], @mean);
        area(0:23, pv_h, 'FaceColor',boje.pv, 'FaceAlpha',0.45, 'EdgeColor','none');
        hold on;
        plot(0:23, pot_h, '-', 'Color',boje.pot, 'LineWidth',1.6);
        plot(0:23, bat_h, '-', 'Color',boje.bat, 'LineWidth',1.4);
        yline(0,'k-','LineWidth',0.5);
        xlabel('Sat'); ylabel('Snaga [kW]'); title(sezone{k});
        grid on; xlim([0 23]);
        if k == 1
            legend({'PV','potrošnja','baterija'},'Location','northwest','Box','off');
        end
    end
    sgtitle(sprintf('Prosječni dnevni profili po sezonama (%d.)', g_rep));

    %% ================================================================
    %% SLIKA 7: Rastav degradacije i zamjena spremnika
    %% ================================================================
    f = figure('Name','Degradacija spremnika','NumberTitle','off', ...
               'Position',[60 60 1000 440]);
    figs(end+1) = f;

    god_os = years(t - t(1)) + 1;   % godina analize

    subplot(1,2,1);
    area(god_os, 100*[bat.Q_kalendarska, bat.Q_ciklicka], 'EdgeColor','none');
    colormap(gca, [0.55 0.70 0.90; 0.90 0.55 0.35]);
    hold on;
    plot(god_os, 100*(1 - bat.SoH), 'k-', 'LineWidth',1.2);
    yline(100*(1 - BAT.SoH_min), 'r--', 'LineWidth',1.4, ...
          'Label','granica zamjene', 'LabelHorizontalAlignment','right', ...
          'LabelVerticalAlignment','top');
    for g = rez.godine_zamjene_bat
        xline(g, ':', 'Color',[0.3 0.3 0.3], 'LineWidth',1.2);
    end
    xlabel('Godina analize'); ylabel('Gubitak kapaciteta [%]');
    title('(a) Rastav blijeđenja kapaciteta');
    legend({'kalendarsko Q_{kal}','ciklusno Q_{cik}','ukupno 1-SoH'}, ...
           'Location','northwest','Box','off');
    grid on; xlim([1 rez.n_god_analiza]);
    ylim([0 100*(1 - BAT.SoH_min) * 1.38]);

    subplot(1,2,2);
    % Udjeli dvaju mehanizama u trenutku zamjene (ili na kraju analize)
    if ~isempty(rez.godine_zamjene_bat)
        gz = rez.godine_zamjene_bat(1);
        [~, iz] = min(abs(god_os - gz));
        iz = max(1, iz - 1);           % stanje neposredno prije zamjene
        naslov = '(b) Stanje neposredno prije zamjene spremnika';
    else
        iz = numel(god_os);
        naslov = '(b) Stanje na kraju perioda analize';
    end
    udjeli = 100*[bat.Q_kalendarska(iz), bat.Q_ciklicka(iz), bat.SoH(iz)];
    hb = bar(1, udjeli, 'stacked');
    hb(1).FaceColor = [0.55 0.70 0.90];
    hb(2).FaceColor = [0.90 0.55 0.35];
    hb(3).FaceColor = [0.80 0.88 0.80];
    for q = 1:3
        y0 = sum(udjeli(1:q-1)) + udjeli(q)/2;
        text(1, y0, strrep(sprintf('%.1f %%', udjeli(q)), '.', ','), ...
             'HorizontalAlignment','center','FontWeight','bold');
    end
    set(gca,'XTick',[]);
    ylabel('Udio nazivnog kapaciteta [%]');
    title(naslov);
    legend({'kalendarski gubitak','ciklusni gubitak','preostali kapacitet'}, ...
           'Location','eastoutside','Box','off');
    ylim([0 100]); grid on;

    %% ================================================================
    %% SPREMANJE SLIKA
    %% ================================================================
    if spremi
        if ~exist(mapa, 'dir'), mkdir(mapa); end
        imena = {'bilanca_mjesecna','tjedni_profili','kaskada_gubitaka', ...
                 'stanje_baterije','financijska_analiza','dnevni_profili', ...
                 'degradacija_spremnika'};
        for i = 1:numel(figs)
            putanja = fullfile(mapa, ['sim_' imena{i} '.pdf']);
            exportgraphics(figs(i), putanja, 'ContentType','vector', 'Resolution',300);
        end
        fprintf('  Spremljeno %d slika u mapu: %s\n', numel(figs), mapa);
    end
end

% ====================================================================
function s = zagrade_godine(v)
    if isempty(v), s = ''; else, s = ['(god. ' strjoin(compose('%d', v), ', ') ')']; end
end

% ====================================================================
function val = getparam(s, ime, zadano)
    if isstruct(s) && isfield(s, ime), val = s.(ime); else, val = zadano; end
end
