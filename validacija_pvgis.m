function V = validacija_pvgis(opcije)
% VALIDACIJA_PVGIS - Usporedba modela PV sustava s proracunom baze PVGIS
%
% Model fotonaponskog sustava izradjen u ovom radu koristi iste ulazne
% podatke (satni niz iz baze PVGIS), ali vlastiti lanac proracuna. Baza
% PVGIS uz satne podatke nudi i gotov proracun godisnjeg prinosa, pa je
% moguca neovisna provjera: isti ulaz, dva neovisna lanca, usporedba izlaza.
%
% Referentne vrijednosti dobivene su upitom na suceljе baze PVGIS:
%
%   https://re.jrc.ec.europa.eu/api/v5_3/PVcalc
%       ?lat=45.795 & lon=15.965            (ista lokacija)
%       & peakpower=90                      (ista nazivna snaga)
%       & angle=36 & aspect=1               (isti nagib i azimut)
%       & raddatabase=PVGIS-SARAH3          (ista baza zracenja)
%       & pvtechchoice=crystSi              (kristalni silicij)
%       & mountingplace=free                (slobodnostojeci moduli)
%       & loss=9.09                         (sistemski gubici modela)
%
% Vrijednost loss odgovara umnosku svih gubitaka modela koji nisu obuhvaceni
% Huldovim modelom (zaprljanje, kabeli, neuskladjenost, pretvorba), kako bi
% usporedba bila poštena. Starenje panela iskljuceno je jer ga PVGIS ne
% modelira.
%
% ULAZ:
%   opcije.spremi_slike : spremi sliku u ../slike (zadano true)
%   opcije.mapa_slika   : odredisna mapa
%
% IZLAZ:
%   V : struct s usporedbom (mjesecne i godisnje vrijednosti, odstupanja)

    if nargin < 1, opcije = struct(); end
    spremi = getparam(opcije, 'spremi_slike', true);
    mapa   = getparam(opcije, 'mapa_slika', fullfile('..','slike'));

    %% =====================================================
    %% REFERENTNE VRIJEDNOSTI IZ BAZE PVGIS
    %% =====================================================
    % Preuzeto navedenim upitom; niz 2005.-2023., baza PVGIS-SARAH3.
    V.pvgis.E_god   = 116528.03;        % [kWh/god] godisnji prinos
    V.pvgis.H_god   = 1571.29;          % [kWh/m2/god] insolacija u ravnini panela
    V.pvgis.SD_god  = 6504.62;          % [kWh] standardna devijacija po godinama
    V.pvgis.l_aoi   = -2.79;            % [%] gubitak zbog upadnoga kuta
    V.pvgis.l_spec  = +1.36;            % [%] spektralna korekcija
    V.pvgis.l_tg    = -8.01;            % [%] temperatura i razina osvjetljenja
    V.pvgis.l_total = -17.60;           % [%] ukupni gubitak
    V.pvgis.E_mj    = [5582.08 6833.77 10540.31 11900.14 12499.13 13254.38 ...
                       13734.66 13128.72 10716.59 8715.88 5064.21 4558.17]';
    V.pvgis.H_mj    = [68.82 84.81 135.89 159.82 171.36 186.45 ...
                       196.08 185.28 146.55 114.76 64.44 57.04]';

    %% =====================================================
    %% VLASTITI MODEL, POD ISTIM UVJETIMA
    %% =====================================================
    [PV, ~, ~, ~, ~] = korisnicko_sucelje();
    data = priprema_meteo_podataka();

    pv_params.eff_stc      = PV.eff_stc;
    pv_params.dc_ac_ratio  = PV.dc_ac_ratio;
    pv_params.deg_godisnje = 0;         % PVGIS ne modelira starenje panela

    T = evalc(['[P_ac, det] = model_pv_panela(data.Gi, data.T, data.V, ' ...
               'data.time, PV.povrsina_m2, pv_params);']);  %#ok<NASGU>

    n_god = data.n_godina;
    mj    = month(data.time);
    god   = year(data.time);

    V.model.E_god = sum(P_ac) / n_god;
    V.model.H_god = sum(data.Gi) / n_god / 1000;
    V.model.E_mj  = accumarray(mj, P_ac,    [12 1]) / n_god;
    V.model.H_mj  = accumarray(mj, data.Gi, [12 1]) / n_god / 1000;
    V.model.PR    = det.performance_ratio;
    V.model.prinos = det.prinos_kWh_kWp;

    [gl, ~] = findgroups(god);
    E_po_god = accumarray(gl, P_ac);
    V.model.SD_god = std(E_po_god);

    V.model.gub_huld   = det.gub_huld_pct;
    V.model.gub_ostali = det.gub_ostali_pct;
    V.model.gub_klip   = det.gub_klip_pct;
    V.model.gub_pret   = det.gub_konv_pct;

    %% =====================================================
    %% ODSTUPANJA
    %% =====================================================
    V.odst.H_god   = 100 * (V.model.H_god / V.pvgis.H_god - 1);
    V.odst.E_god   = 100 * (V.model.E_god / V.pvgis.E_god - 1);
    V.odst.SD_god  = 100 * (V.model.SD_god / V.pvgis.SD_god - 1);
    V.odst.E_mj    = 100 * (V.model.E_mj ./ V.pvgis.E_mj - 1);
    V.odst.H_mj    = 100 * (V.model.H_mj ./ V.pvgis.H_mj - 1);
    V.odst.E_mj_apsolutno = mean(abs(V.odst.E_mj));

    % Model ne obuhvaca korekciju upadnoga kuta ni spektralnu korekciju,
    % koje PVGIS primjenjuje. Primjenom istih faktora usporedba postaje
    % izravna.
    V.k_aoi_spec = (1 + V.pvgis.l_aoi/100) * (1 + V.pvgis.l_spec/100);
    V.odst.E_god_korigirano = 100 * (V.model.E_god * V.k_aoi_spec / V.pvgis.E_god - 1);
    V.model.PR_korigirano   = V.model.PR * V.k_aoi_spec;
    V.pvgis.PR              = 1 + V.pvgis.l_total/100;

    %% =====================================================
    %% ISPIS
    %% =====================================================
    crta = [repmat('-', 1, 68) newline];
    fprintf('%s', crta);
    fprintf('  VALIDACIJA MODELA PV SUSTAVA PREMA PRORACUNU BAZE PVGIS\n');
    fprintf('%s', crta);
    fprintf('  Razdoblje: %s | baza: PVGIS-SARAH3 | %d kWp, %d deg, azimut %d deg\n', ...
            data.godina_raspon, round(PV.povrsina_m2*PV.eff_stc), 36, 1);
    fprintf('%s', crta);
    fprintf('  %-34s %10s %10s %8s\n', '', 'model', 'PVGIS', 'odst.');
    fprintf('  %-34s %10.1f %10.1f %7.2f %%\n', 'Insolacija u ravnini [kWh/m2]', ...
            V.model.H_god, V.pvgis.H_god, V.odst.H_god);
    fprintf('  %-34s %10.0f %10.0f %7.2f %%\n', 'Godisnji prinos [kWh]', ...
            V.model.E_god, V.pvgis.E_god, V.odst.E_god);
    fprintf('  %-34s %10.0f %10.0f %7.2f %%\n', 'Standardna devijacija [kWh]', ...
            V.model.SD_god, V.pvgis.SD_god, V.odst.SD_god);
    fprintf('  %-34s %10.4f %10.4f %7.2f %%\n', 'Omjer iskoristenosti PR', ...
            V.model.PR, V.pvgis.PR, 100*(V.model.PR/V.pvgis.PR - 1));
    fprintf('%s', crta);
    fprintf('  Uz korekciju upadnoga kuta i spektra (faktor %.4f):\n', V.k_aoi_spec);
    fprintf('  %-34s %10.0f %10.0f %7.2f %%\n', 'Godisnji prinos [kWh]', ...
            V.model.E_god*V.k_aoi_spec, V.pvgis.E_god, V.odst.E_god_korigirano);
    fprintf('  %-34s %10.4f %10.4f %7.2f %%\n', 'Omjer iskoristenosti PR', ...
            V.model.PR_korigirano, V.pvgis.PR, ...
            100*(V.model.PR_korigirano/V.pvgis.PR - 1));
    fprintf('%s', crta);
    fprintf('  Mj |  H model |  H PVGIS | odst. |  E model |  E PVGIS | odst.\n');
    for m = 1:12
        fprintf('  %2d | %8.1f | %8.1f | %+5.1f %% | %8.0f | %8.0f | %+5.1f %%\n', ...
                m, V.model.H_mj(m), V.pvgis.H_mj(m), V.odst.H_mj(m), ...
                V.model.E_mj(m), V.pvgis.E_mj(m), V.odst.E_mj(m));
    end
    fprintf('%s', crta);
    fprintf('  Srednje apsolutno mjesecno odstupanje prinosa: %.1f %%\n', ...
            V.odst.E_mj_apsolutno);
    fprintf('%s', crta);

    %% =====================================================
    %% GRAFICKI PRIKAZ
    %% =====================================================
    f = figure('Name','Validacija prema PVGIS-u','NumberTitle','off', ...
               'Position',[60 60 1000 420]);
    V.figura = f;

    bb = [0.15 0.40 0.80];  bo = [0.95 0.70 0.10];

    subplot(1,2,1);
    hb = bar(1:12, [V.model.E_mj, V.pvgis.E_mj]);
    hb(1).FaceColor = bb;  hb(2).FaceColor = bo;
    xlabel('Mjesec'); ylabel('Prinos [kWh]');
    title('(a) Mjesečni prinos: model i PVGIS');
    legend({'model ovoga rada','proračun PVGIS'}, 'Location','northwest','Box','off');
    grid on; xlim([0.4 12.6]);

    subplot(1,2,2);
    hb2 = bar(1:12, V.odst.E_mj, 'FaceColor',[0.80 0.35 0.25], 'EdgeColor','none');
    hold on;
    yline(0, 'k-', 'LineWidth',0.8);
    yline(V.odst.E_god, '--', 'Color',bb, 'LineWidth',1.4, ...
          'Label',strrep(sprintf('godišnje %+.1f %%', V.odst.E_god), '.', ','), ...
          'LabelHorizontalAlignment','left');
    xlabel('Mjesec'); ylabel('Odstupanje modela [%]');
    title('(b) Odstupanje po mjesecima');
    grid on; xlim([0.4 12.6]);
    uistack(hb2, 'top');

    if spremi
        if ~exist(mapa, 'dir'), mkdir(mapa); end
        exportgraphics(f, fullfile(mapa, 'sim_validacija_pvgis.pdf'), ...
                       'ContentType','vector', 'Resolution',300);
        fprintf('  Slika spremljena u: %s\n', mapa);
    end
end

% ====================================================================
function val = getparam(s, ime, zadano)
    if isstruct(s) && isfield(s, ime), val = s.(ime); else, val = zadano; end
end
