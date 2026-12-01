function figs = crtaj_osjetljivost(OS)
% CRTAJ_OSJETLJIVOST - Graficki prikazi rezultata analize osjetljivosti.
%
% ULAZ:  OS - struct iz analiza_osjetljivosti()
% IZLAZ: figs - vektor rukovatelja figurama

    figs = gobjects(0);
    bb = [0.15 0.40 0.80];  bz = [0.20 0.60 0.25];  br = [0.80 0.10 0.10];

    %% --- Slika: dimenzioniranje ---
    f = figure('Name','Osjetljivost - dimenzioniranje','NumberTitle','off', ...
               'Position',[60 60 1100 560]);
    figs(end+1) = f;

    subplot(2,2,1);
    plot(OS.bat.kapacitet, OS.bat.npv/1000, '-o', 'Color',bz, 'LineWidth',1.8, ...
         'MarkerFaceColor','w'); hold on;
    yline(OS.ref.npv_pv/1000, '--', 'Color',bb, 'LineWidth',1.2);
    xlabel('Kapacitet baterije [kWh]'); ylabel('NPV [tis. EUR]');
    title('(a) NPV prema kapacitetu baterije');
    legend({'PV + baterija','samo PV'},'Location','southwest','Box','off');
    grid on;

    subplot(2,2,2);
    yyaxis left;
    plot(OS.bat.kapacitet, OS.bat.self_suff, '-o','LineWidth',1.6,'MarkerFaceColor','w');
    ylabel('Samodostatnost [%]');
    yyaxis right;
    plot(OS.bat.kapacitet, OS.bat.efc_god, '--s','LineWidth',1.4,'MarkerFaceColor','w');
    ylabel('EFC [1/god]');
    xlabel('Kapacitet baterije [kWh]');
    title('(b) Samodostatnost i iskorištenost baterije'); grid on;

    subplot(2,2,3);
    plot(OS.pv.kWp, OS.pv.npv/1000, '-o', 'Color',bz, 'LineWidth',1.8,'MarkerFaceColor','w');
    hold on;
    plot(OS.pv.kWp, OS.pv.npv_samo_pv/1000, '--s','Color',bb,'LineWidth',1.5,'MarkerFaceColor','w');
    xlabel('Instalirana snaga PV-a [kWp]'); ylabel('NPV [tis. EUR]');
    title('(c) NPV prema veličini PV sustava');
    legend({'PV + baterija','samo PV'},'Location','southeast','Box','off');
    grid on;

    subplot(2,2,4);
    yyaxis left;
    plot(OS.pv.kWp, OS.pv.self_suff, '-o','LineWidth',1.6,'MarkerFaceColor','w');
    ylabel('Samodostatnost [%]');
    yyaxis right;
    plot(OS.pv.kWp, OS.pv.self_consump, '--s','LineWidth',1.4,'MarkerFaceColor','w');
    ylabel('Samopotrošnja [%]');
    xlabel('Instalirana snaga PV-a [kWp]');
    title('(d) Samodostatnost i samopotrošnja'); grid on;

    %% --- Slika: financijski parametri ---
    f = figure('Name','Osjetljivost - financijski parametri','NumberTitle','off', ...
               'Position',[60 60 1100 560]);
    figs(end+1) = f;

    subplot(2,2,1);
    plot(100*OS.disk.stopa, OS.disk.npv/1000, '-o','Color',bz,'LineWidth',1.8,'MarkerFaceColor','w');
    hold on;
    plot(100*OS.disk.stopa, OS.disk.npv_pv/1000, '--s','Color',bb,'LineWidth',1.5,'MarkerFaceColor','w');
    yline(0,'k--');
    xlabel('Diskontna stopa [%]'); ylabel('NPV [tis. EUR]');
    title('(a) Osjetljivost na diskontnu stopu');
    legend({'PV + baterija','samo PV'},'Location','northeast','Box','off'); grid on;

    subplot(2,2,2);
    plot(100*OS.rast.stopa, OS.rast.npv/1000, '-o','Color',bz,'LineWidth',1.8,'MarkerFaceColor','w');
    hold on;
    plot(100*OS.rast.stopa, OS.rast.npv_pv/1000, '--s','Color',bb,'LineWidth',1.5,'MarkerFaceColor','w');
    yline(0,'k--');
    if ~isnan(OS.granica.rast_npv_nula)
        xline(100*OS.granica.rast_npv_nula, ':', 'Color',br, 'LineWidth',1.4);
    end
    xlabel('Godišnji rast tarife [%]'); ylabel('NPV [tis. EUR]');
    title('(b) Osjetljivost na rast tarife');
    legend({'PV + baterija','samo PV'},'Location','northwest','Box','off'); grid on;

    subplot(2,2,3);
    plot(OS.cbat.cijena, OS.cbat.npv_marg/1000, '-o','Color',br,'LineWidth',1.8,'MarkerFaceColor','w');
    hold on; yline(0,'k--');
    xlabel('Cijena baterije [EUR/kWh]'); ylabel('Marginalni NPV baterije [tis. EUR]');
    title('(c) Granična cijena baterije'); grid on;

    subplot(2,2,4);
    [C, R] = meshgrid(OS.mreza.cijena_bat, 100*OS.mreza.rast);
    contourf(C, R, OS.mreza.npv_marg/1000, 14, 'LineColor','none'); hold on;
    [cc, hh] = contour(C, R, OS.mreza.npv_marg, [0 0], 'k-', 'LineWidth',2);
    clabel(cc, hh, 'LabelSpacing',400, 'Color','k');
    colormap(gca, parula); cb = colorbar; cb.Label.String = 'marg. NPV [tis. EUR]';
    xlabel('Cijena baterije [EUR/kWh]'); ylabel('Rast tarife [%/god]');
    title('(d) Područje isplativosti baterije');

    %% --- Slika: regulatorni parametri ---
    f = figure('Name','Osjetljivost - regulatorni okvir','NumberTitle','off', ...
               'Position',[60 60 1000 440]);
    figs(end+1) = f;

    subplot(1,2,1);
    plot(OS.otkup.faktor, OS.otkup.npv/1000, '-o','Color',bz,'LineWidth',1.8, ...
         'MarkerFaceColor','w'); hold on;
    plot(OS.otkup.faktor, OS.otkup.npv_pv/1000, '--s','Color',bb,'LineWidth',1.5, ...
         'MarkerFaceColor','w');
    yyaxis right;
    plot(OS.otkup.faktor, OS.otkup.npv_marg/1000, '-^','Color',br,'LineWidth',1.6, ...
         'MarkerFaceColor','w');
    ylabel('Marginalni NPV baterije [tis. EUR]');
    yline(0,'k:');
    ax = gca; ax.YAxis(2).Color = br;
    yyaxis left; ylabel('NPV [tis. EUR]'); ax.YAxis(1).Color = 'k';
    xlabel('Otkupni faktor  C_i / c_{kup}  [-]');
    title('(a) Utjecaj otkupnoga faktora');
    legend({'PV + baterija','samo PV','marginalni NPV baterije'}, ...
           'Location','northwest','Box','off');
    grid on;

    subplot(1,2,2);
    plot(OS.naknada.iznos*1000, OS.naknada.npv/1000, '-o','Color',bz,'LineWidth',1.8, ...
         'MarkerFaceColor','w'); hold on;
    plot(OS.naknada.iznos*1000, OS.naknada.npv_pv/1000, '--s','Color',bb,'LineWidth',1.5, ...
         'MarkerFaceColor','w');
    yyaxis right;
    plot(OS.naknada.iznos*1000, OS.naknada.npv_marg/1000, '-^','Color',br, ...
         'LineWidth',1.6,'MarkerFaceColor','w');
    yline(0,'k:');
    ylabel('Marginalni NPV baterije [tis. EUR]');
    ax = gca; ax.YAxis(2).Color = br;
    yyaxis left; ylabel('NPV [tis. EUR]'); ax.YAxis(1).Color = 'k';
    xlabel('Naknada na predanu energiju [EUR/MWh]');
    title('(b) Utjecaj naknade na predanu energiju');
    legend({'PV + baterija','samo PV','marginalni NPV baterije'}, ...
           'Location','northeast','Box','off');
    grid on;

    %% --- Slika: tornado (oba scenarija, zajednicki poredak redaka) ---
    f = figure('Name','Tornado','NumberTitle','off','Position',[60 60 1150 520]);
    figs(end+1) = f;
    nT = numel(OS.tornado.ime);

    % lijevo: pun sustav; desno: samo fotonaponski sustav
    panel = { 'PV + baterija', OS.tornado.npv_lo,    OS.tornado.npv_hi, ...
              OS.tornado.npv_ref,    bb; ...
              'samo PV',       OS.tornado.npv_lo_pv, OS.tornado.npv_hi_pv, ...
              OS.tornado.npv_ref_pv, bz };

    % zajednicka os x, da se rasponi mogu usporedjivati
    svi = [OS.tornado.npv_lo, OS.tornado.npv_hi, ...
           OS.tornado.npv_lo_pv, OS.tornado.npv_hi_pv] / 1000;
    xl  = [min(svi) max(svi)] + [-1 1]*0.04*range(svi);

    for p = 1:2
        subplot(1,2,p); hold on;
        for i = 1:nT
            x1 = min(panel{p,2}(i), panel{p,3}(i))/1000;
            x2 = max(panel{p,2}(i), panel{p,3}(i))/1000;
            fill([x1 x2 x2 x1], i + [-0.32 -0.32 0.32 0.32], panel{p,5}, ...
                 'FaceAlpha',0.75, 'EdgeColor','k');
        end
        xline(panel{p,4}/1000, 'k--', 'LineWidth',1.5);
        if p == 1
            set(gca,'YTick',1:nT,'YTickLabel',OS.tornado.ime);
        else
            set(gca,'YTick',1:nT,'YTickLabel',[]);
        end
        xlabel('NPV [tis. EUR]');
        slovo = char('a' + p - 1);
        title(sprintf('(%s) %s (referentno %.0f tis. EUR)', ...
                      slovo, panel{p,1}, panel{p,4}/1000));
        grid on; box on; ylim([0.4 nT+0.6]); xlim(xl);
    end

    %% --- Slika: Monte Carlo ---
    f = figure('Name','Monte Carlo tarife','NumberTitle','off','Position',[60 60 1000 440]);
    figs(end+1) = f;

    subplot(1,2,1);
    histogram(OS.mc.npv/1000, 45, 'FaceColor',bz, 'EdgeColor','none', ...
              'Normalization','probability'); hold on;
    histogram(OS.mc.npv_pv/1000, 45, 'FaceColor',bb, 'EdgeColor','none', ...
              'FaceAlpha',0.5, 'Normalization','probability');
    xline(0, 'k--', 'LineWidth',1.5);
    xlabel('NPV [tis. EUR]'); ylabel('Vjerojatnost');
    title(sprintf('(a) Raspodjela NPV-a (\\sigma = %.0f %%/god)', ...
                  100*OS.mc.sigma));
    legend({'PV + baterija','samo PV'},'Location','northeast','Box','off');
    grid on;

    subplot(1,2,2);
    histogram(OS.mc.npv_marg/1000, 45, 'FaceColor',br, 'EdgeColor','none', ...
              'Normalization','probability');
    hold on; xline(0, 'k--', 'LineWidth',1.5);
    xlabel('Marginalni NPV baterije [tis. EUR]'); ylabel('Vjerojatnost');
    title(strrep(sprintf('(b) Baterija povećava NPV u %.1f %% scenarija', ...
                 100*OS.mc.p_bat_isplativa), '.', ','));
    grid on;
end



% ====================================================================
function val = getparam(s, ime, zadano) %#ok<DEFNU>
    if isstruct(s) && isfield(s, ime), val = s.(ime); else, val = zadano; end
end
