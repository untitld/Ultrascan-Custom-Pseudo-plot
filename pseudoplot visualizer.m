% ============================================================
% Dynamic Multi-Dataset Overlay + Quality Control Visualization
% ============================================================

% ---------------------------
% Detect all tables in workspace
% ---------------------------
tableFiles = {}; %all viable tables in the directory with this script
pTableFiles = {}; %all tables in the directory with this script
directory_path = '.' %sets directory to current
file_info = dir(directory_path) %creates a list of all the files
for i = 1:length(file_info)
    item = file_info(i) %selects one file from the list
    for j = 1:length(item)
        fileName = split(item(j).name, '.')
        file_extension = fileName{end}
        if strcmp(file_extension, 'csv') %checks if the file is .csv
            pTableFiles{end+1} = item(j).name
        end
    end
end

%iterates through all the csv files in your directory and searches for one
%that starts with "sedimentation coefficient..."
for i = 1:length(pTableFiles)
    tableCheck = readtable(pTableFiles{i}, 'Range', [1, 1, 2, 2])
    if tableCheck.Properties.VariableDescriptions{1} == "Sedimentation Coefficient corrected for water at 20°C"
        tableFiles{end + 1} = pTableFiles{i}
    else
        disp([pTableFiles{i} "is not a viable table to be used"])
    end
end
nDatasets = length(tableFiles);
if nDatasets == 0
    error('No table variables found in workspace.');
else
    disp(['Found ', num2str(nDatasets), ' dataset(s): ', strjoin(tableFiles, ', ')]);
end

% ---------------------------
% Load and process datasets
% ---------------------------
x = cell(1,nDatasets); y = cell(1,nDatasets); z = cell(1,nDatasets);

for i = 1:nDatasets
    T = readtable(tableFiles{i});
    
    % Extract numeric columns
    x{i} = T{:,1};
    y{i} = T{:,2};
    z{i} = T{:,3};
    
    % Remove zero values
    idx = z{i} > 0;
    x{i} = x{i}(idx);
    y{i} = y{i}(idx);
    z{i} = z{i}(idx);
    
    % Normalize total signal
    z{i} = z{i} / sum(z{i});
end

% ---------------------------
% Shared grid (union domain) — HIGH RESOLUTION
% ---------------------------
nx = 600; ny = 600;
xmin = min(cellfun(@min,x)); xmax = max(cellfun(@max,x));
ymin = min(cellfun(@min,y)); ymax = max(cellfun(@max,y));
xi = linspace(xmin,xmax,nx);
yi = linspace(ymin,ymax,ny);
[XI,YI] = meshgrid(xi,yi);
%find average position of data%
sumX = 0;
sumY = 0;
totalPoints = 0;
xMax = 0;
yMax = 0;
xMin = 20;
yMin = 20;
for i=1:nDatasets
    if max(x{i}) > xMax
        xMax = max(x{i});
    end
    if max(y{i}) > yMax
        yMax = max(y{i});
    end
    if min(x{i}) < xMin
        xMin = min(x{i});
    end
    if min(y{i}) < yMin
        yMin = min(y{i});
    end
    for j=1:length(z{i})
        if z{i}(j) > .00001
            sumX = sumX + x{i}(j);
            totalPoints = totalPoints + 1;
            sumY = sumY + y{i}(j);
        end
    end
end
graphCenterX = sumX/totalPoints;
graphCenterY = sumY/totalPoints;
% ---------------------------
% Interpolation, smoothing, and safe RGB mapping
% ---------------------------
nBase = 256; nWhite = 24;
colorMapsAvailable = {'parula','hot','turbo','winter','spring','summer','autumn','cool'};
ZI = cell(1,nDatasets);
cmapCell = cell(1,nDatasets);

for i = 1:nDatasets
    % Assign colormap (cycle if needed)
    cmapName = colorMapsAvailable{mod(i-1,length(colorMapsAvailable))+1};
    base = feval(cmapName,nBase);
    ramp = linspace(1,base(1,1),nWhite)';
    cmapCell{i} = [[ramp ramp ramp]; base];
    
    % Interpolate
    F = scatteredInterpolant(x{i},y{i},z{i},'natural','none');
    ZI{i} = F(XI,YI);
    
    % Gentle smoothing
    sigma = 2 + 2*(i>1);
    ZI{i} = imgaussfilt(ZI{i}, sigma);
    
    % Mask NaNs
    ZI{i}(isnan(ZI{i})) = NaN;
end

% Safe RGB mapping function
mapRGB = @(Z,cmap) reshape( ...
    cmap(max(1,min(size(cmap,1), round((Z-min(Z(:)))/max(eps,max(Z(:))-min(Z(:)))*(size(cmap,1)-1))+1)),:), ...
    [size(Z),3] ...
);

% ---------------------------
% Optional downsampling for Illustrator stability
% ---------------------------
downsampleFactor = 1;
XI_ds = XI(1:downsampleFactor:end,1:downsampleFactor:end);
YI_ds = YI(1:downsampleFactor:end,1:downsampleFactor:end);

% ---------------------------
% Plot figure
% ---------------------------
figure('Color','w'); hold on

for i = 1:nDatasets
    Z_ds = ZI{i}(1:downsampleFactor:end,1:downsampleFactor:end);
    RGB_ds = mapRGB(Z_ds, cmapCell{i});
    surf(XI_ds,YI_ds,Z_ds,RGB_ds,'EdgeColor','none','FaceAlpha',1);
end

axis equal tight; view(2); grid off;
set(gca,'FontName','Arial','FontSize',12,'FontWeight','bold','LineWidth',2,'TickDir','out');
xlabel('Sedimentation','FontName','Arial','FontSize',12,'FontWeight','bold');
ylabel('Frictional Ratio','FontName','Arial','FontSize',12,'FontWeight','bold');
title('Auto GA Overlay','FontName','Arial','FontSize',12,'FontWeight','bold');

% margins for axis limits
xMargin = (xMax - xMin)*.2
yMargin = (yMax - yMin)*.2
xlim([xMin-xMargin xMax+xMargin]); ylim([yMin-yMargin yMax+yMargin]);
shading interp; lighting none; alpha(1);

% ---------------------------
% Export — Illustrator-compatible SVG + PDF
% ---------------------------
svgFile = fullfile(pwd,'overlay_figure_smooth.svg');
pdfFile = fullfile(pwd,'overlay_figure_smooth.pdf');

drawnow
set(gcf,'Renderer','painters'); fclose('all');

try
    % Vector SVG
    print(gcf, svgFile, '-dsvg','-vector');
    disp(['SVG exported successfully: ', svgFile]);
    
    % PDF at 300 DPI
    print(gcf, pdfFile, '-dpdf','-vector','-r300');
    disp(['PDF exported successfully: ', pdfFile]);

end
