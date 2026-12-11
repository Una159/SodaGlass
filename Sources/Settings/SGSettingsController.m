#import "SGSettingsController.h"
#import "../Core/SGCore.h"
#import "../Diagnostics/SGDiagnostics.h"
#import "../../SGTheme.h"

static SGSettingsRefreshHandler SGRefreshHandler;
static SGSettingsVisibleTabsProvider SGVisibleTabsProvider;
static SGSettingsHideTabKeyProvider SGHideTabKeyProvider;

void SGSettingsConfigureRuntime(SGSettingsRefreshHandler refreshHandler,
                                SGSettingsVisibleTabsProvider visibleTabsProvider,
                                SGSettingsHideTabKeyProvider hideTabKeyProvider) {
    SGRefreshHandler=[refreshHandler copy];
    SGVisibleTabsProvider=[visibleTabsProvider copy];
    SGHideTabKeyProvider=[hideTabKeyProvider copy];
}
static void SGSettingsRefresh(UIWindow *window) { if(window && SGRefreshHandler) SGRefreshHandler(window); }
static NSArray<NSNumber *> *SGSettingsVisibleTabs(void) { return SGVisibleTabsProvider ? SGVisibleTabsProvider() : @[@0,@1,@2,@3,@4]; }
static NSString *SGSettingsHideTabKey(NSUInteger index) { return SGHideTabKeyProvider ? SGHideTabKeyProvider(index) : [NSString stringWithFormat:@"SodaGlass.hide.tab.%lu",(unsigned long)index]; }

@interface SGSettingsController : UITableViewController
@property(nonatomic,weak) UIWindow *hostWindow;
@end
@implementation SGSettingsController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"SodaGlass";
    self.tableView.backgroundColor=UIColor.clearColor;
    self.view.backgroundColor=UIColor.systemGroupedBackgroundColor;
    self.tableView.separatorInset=UIEdgeInsetsMake(0,58,0,16);
    self.tableView.separatorColor=[UIColor.separatorColor colorWithAlphaComponent:.28];
    if (@available(iOS 15.0,*)) self.tableView.sectionHeaderTopPadding=18;
    if (@available(iOS 13.0,*)) {
        UINavigationBarAppearance *nav=[UINavigationBarAppearance new];
        [nav configureWithTransparentBackground];
        UIVisualEffect *navEffect=SGThemeEffect();
        nav.backgroundEffect=[navEffect isKindOfClass:UIBlurEffect.class] ? (UIBlurEffect *)navEffect : [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial];
        nav.backgroundColor=UIColor.clearColor;
        self.navigationController.navigationBar.standardAppearance=nav;
        self.navigationController.navigationBar.scrollEdgeAppearance=nav;
        self.navigationController.navigationBar.compactAppearance=nav;
    }
    [self setupStudioHeader];
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(close)];
}
- (void)setupStudioHeader {
    CGFloat width=MAX(self.view.bounds.size.width, UIScreen.mainScreen.bounds.size.width);
    UIView *header=[[UIView alloc] initWithFrame:CGRectMake(0,0,width,204)];
    header.backgroundColor=UIColor.clearColor;

    UIVisualEffect *effect=SGThemeEffect();
    if(!effect) effect=[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial];
    UIVisualEffectView *hero=[[UIVisualEffectView alloc] initWithEffect:effect];
    hero.frame=CGRectMake(18,14,MAX(0,width-36),170);
    hero.layer.cornerRadius=30;
    hero.layer.cornerCurve=kCACornerCurveContinuous;
    hero.layer.masksToBounds=YES;
    hero.userInteractionEnabled=YES;

    UIView *sheen=[[UIView alloc] initWithFrame:hero.bounds];
    sheen.userInteractionEnabled=NO;
    sheen.backgroundColor=[UIColor.whiteColor colorWithAlphaComponent:.035];
    sheen.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    [hero.contentView addSubview:sheen];

    UILabel *title=[[UILabel alloc] initWithFrame:CGRectMake(24,22,hero.bounds.size.width-48,38)];
    title.text=@"SodaGlass";
    title.textColor=UIColor.labelColor;
    title.font=[UIFont systemFontOfSize:28 weight:UIFontWeightBold];
    [hero.contentView addSubview:title];

    UILabel *sub=[[UILabel alloc] initWithFrame:CGRectMake(24,62,hero.bounds.size.width-48,44)];
    sub.text=[NSString stringWithFormat:@"汽水音乐 %@ · iOS %@\nLiquid Glass 控制中心",NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"]?:@"-",UIDevice.currentDevice.systemVersion];
    sub.numberOfLines=2;
    sub.textColor=UIColor.secondaryLabelColor;
    sub.font=[UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    [hero.contentView addSubview:sub];

    UILabel *badge=[[UILabel alloc] initWithFrame:CGRectMake(24,112,112,24)];
    badge.text=[NSString stringWithFormat:@"  %@  %@",SGPluginVersion,SGPrefBool(@"SodaGlass.enabled",YES)?@"运行正常":@"已停用"];
    badge.textColor=UIColor.labelColor;
    badge.font=[UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightSemibold];
    badge.backgroundColor=[UIColor.tertiarySystemFillColor colorWithAlphaComponent:.55];
    badge.layer.cornerRadius=12;
    badge.layer.cornerCurve=kCACornerCurveContinuous;
    badge.clipsToBounds=YES;
    [hero.contentView addSubview:badge];

    UISwitch *master=[UISwitch new];
    master.tag=0; master.on=SGPrefBool(@"SodaGlass.enabled",YES);
    [master addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
    master.frame=CGRectMake(hero.bounds.size.width-75,111,51,31);
    master.autoresizingMask=UIViewAutoresizingFlexibleLeftMargin;
    [hero.contentView addSubview:master];

    UILabel *support=[[UILabel alloc] initWithFrame:CGRectMake(24,146,hero.bounds.size.width-48,18)];
    support.text=@"发现 ✓   听视频 ✓   音乐 ○   福利 ○   我的 ✓   设置 ✓";
    support.textColor=UIColor.secondaryLabelColor;
    support.font=[UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
    support.adjustsFontSizeToFitWidth=YES; support.minimumScaleFactor=.72;
    [hero.contentView addSubview:support];

    [header addSubview:hero];
    self.tableView.tableHeaderView=header;
}
- (void)close { [self dismissViewControllerAnimated:YES completion:^{ if(self.hostWindow) SGSettingsRefresh(self.hostWindow); SGThemeRefresh(); }]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 7; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return section==0?3:section==1?SGThemeKeys().count:section==2?3:section==3?5:section==4?3:section==5?2:2; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section { return @[@"快捷控制",@"页面组件",@"材质与动画",@"底栏",@"隐藏与精简",@"高级工具",@"关于与维护"][section]; }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if(section==0) return @"常用开关集中在这里；插件总开关位于顶部状态卡。";
    if(section==1) return @"按已识别的原生组件应用效果；未命中的模块不会强行修改页面。";
    if(section==3) return @"保留汽水原始 ESTabBar 事件链；隐藏后剩余标签自动居中，至少保留一个入口。";
    if(section==4) return @"只改变界面可见性，不删除数据。隐藏整个底栏后可从汽水音乐设置页右上角打开 SodaGlass。";
    if(section==5) return @"开发诊断集中在高级工具，不影响普通使用。";
    return nil;
}
- (UITableViewCell *)baseCell:(NSString *)title detail:(NSString *)detail symbol:(NSString *)symbol {
    UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.textLabel.text=title; cell.detailTextLabel.text=detail; cell.detailTextLabel.numberOfLines=2;
    if(@available(iOS 13.0,*)){ cell.imageView.image=[UIImage systemImageNamed:symbol]; cell.imageView.tintColor=UIColor.systemBlueColor; }
    cell.backgroundColor=UIColor.clearColor;
    UIVisualEffect *effect=SGThemeEffect();
    if(!effect) effect=[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial];
    UIVisualEffectView *glass=[[UIVisualEffectView alloc] initWithEffect:effect];
    glass.userInteractionEnabled=NO;
    glass.backgroundColor=UIColor.clearColor;
    cell.backgroundView=glass;
    UIView *selected=[UIView new];
    selected.backgroundColor=[UIColor.tertiarySystemFillColor colorWithAlphaComponent:.30];
    cell.selectedBackgroundView=selected;
    return cell;
}
- (void)changed:(UISwitch *)sender {
    NSString *key=nil;
    if(sender.tag<3) key=@[@"SodaGlass.enabled",@"SodaGlass.tabTransparent",@"SodaGlass.experimentalProxy"][sender.tag];
    else if(sender.tag==99) key=@"SodaGlass.modulesEnabled";
    else if(sender.tag>=100 && sender.tag<100+SGThemeKeys().count) key=[@"SodaGlass.module." stringByAppendingString:SGThemeKeys()[sender.tag-100]];
    else if(sender.tag>=300 && sender.tag<=302) key=@[@"SodaGlass.hide.bottom",@"SodaGlass.hide.coin",@"SodaGlass.hide.duration"][sender.tag-300];
    else if(sender.tag>=400 && sender.tag<405){ NSUInteger i=sender.tag-400; if(sender.on && SGSettingsVisibleTabs().count<=1){ sender.on=NO; return; } key=SGSettingsHideTabKey(i); }
    if(!key) return; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:key];
    if(self.hostWindow) SGSettingsRefresh(self.hostWindow); SGThemeRefresh(); [self.tableView reloadData];
}
- (void)parameter:(UIControl *)sender {
    if([sender isKindOfClass:UISegmentedControl.class]){
        NSString *key=sender.tag==210?@"SodaGlass.studioStyle":@"SodaGlass.material";
        [NSUserDefaults.standardUserDefaults setInteger:((UISegmentedControl *)sender).selectedSegmentIndex forKey:key];
        if(sender.tag==210) [self setupStudioHeader];
    } else if([sender isKindOfClass:UISlider.class]) [NSUserDefaults.standardUserDefaults setFloat:((UISlider *)sender).value forKey:sender.tag==201?@"SodaGlass.globalRadius":@"SodaGlass.globalAlpha"];
    if(self.hostWindow) SGSettingsRefresh(self.hostWindow); SGThemeRefresh();
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell=nil;
    if(path.section==0){
        NSUInteger i=path.row; NSArray *titles=@[@"底栏透明化",@"悬浮液态玻璃",@"页面组件适配"]; NSArray *details=@[@"清理原始底色并保留布局",@"整块原生玻璃 + 原始按钮 + 选中 Lens",@"按已确认组件规则应用效果"]; NSArray *symbols=@[@"rectangle.bottomthird.inset.filled",@"drop.fill",@"square.3.layers.3d"];
        cell=[self baseCell:titles[i] detail:details[i] symbol:symbols[i]];
        UISwitch *sw=[UISwitch new];
        if(i<2){ sw.tag=i+1; NSString *key=i==0?@"SodaGlass.tabTransparent":@"SodaGlass.experimentalProxy"; sw.on=SGPrefBool(key,i==0); [sw addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged]; }
        else { sw.tag=99; sw.on=SGPrefBool(@"SodaGlass.modulesEnabled",YES); [sw addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged]; }
        cell.accessoryView=sw;
    } else if(path.section==1){
        cell=[self baseCell:SGThemeTitles()[path.row] detail:@"跟随当前页面自动识别并应用" symbol:@"square.3.layers.3d"]; UISwitch *sw=[UISwitch new]; sw.tag=100+path.row; sw.on=SGPrefBool([@"SodaGlass.module." stringByAppendingString:SGThemeKeys()[path.row]],YES); [sw addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged]; cell.accessoryView=sw;
    } else if(path.section==2){
        if(path.row==0){ cell=[self baseCell:@"材质风格" detail:@"标准 / 通透 / 磨砂" symbol:@"circle.lefthalf.filled"]; UISegmentedControl *seg=[[UISegmentedControl alloc] initWithItems:@[@"标准",@"通透",@"磨砂"]]; seg.selectedSegmentIndex=MAX(0,MIN(2,[([NSUserDefaults.standardUserDefaults objectForKey:@"SodaGlass.material"]?:@2) integerValue])); [seg addTarget:self action:@selector(parameter:) forControlEvents:UIControlEventValueChanged]; cell.accessoryView=seg; }
        else { cell=[self baseCell:path.row==1?@"全局圆角":@"全局不透明度" detail:path.row==1?@"控制材质容器圆角":@"控制材质透明程度" symbol:path.row==1?@"square.roundedbottom":@"circle.dotted"]; UISlider *slider=[[UISlider alloc] initWithFrame:CGRectMake(0,0,140,36)]; slider.tag=200+path.row; slider.minimumValue=path.row==1?8:.4; slider.maximumValue=path.row==1?48:1; slider.value=SGPrefFloat(path.row==1?@"SodaGlass.globalRadius":@"SodaGlass.globalAlpha",path.row==1?24:1,slider.minimumValue,slider.maximumValue); slider.continuous=NO; [slider addTarget:self action:@selector(parameter:) forControlEvents:UIControlEventValueChanged]; cell.accessoryView=slider; }
    } else if(path.section==3){
        NSArray *titles=@[@"隐藏发现",@"隐藏听抖音",@"隐藏音乐",@"隐藏福利",@"隐藏我的"]; cell=[self baseCell:titles[path.row] detail:@"隐藏后其余标签自动重排" symbol:@"rectangle.bottomthird.inset.filled"]; UISwitch *sw=[UISwitch new]; sw.tag=400+path.row; sw.on=SGPrefBool(SGSettingsHideTabKey(path.row),NO); sw.enabled=sw.on||SGSettingsVisibleTabs().count>1; [sw addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged]; cell.accessoryView=sw;
    } else if(path.section==4){
        NSArray *titles=@[@"隐藏整个底栏",@"隐藏金币挂件",@"隐藏听歌时长卡片"]; NSArray *symbols=@[@"rectangle.slash",@"dollarsign.circle",@"clock"]; cell=[self baseCell:titles[path.row] detail:@"可随时恢复" symbol:symbols[path.row]]; UISwitch *sw=[UISwitch new]; sw.tag=300+path.row; sw.on=SGPrefBool(@[@"SodaGlass.hide.bottom",@"SodaGlass.hide.coin",@"SodaGlass.hide.duration"][path.row],NO); [sw addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged]; cell.accessoryView=sw;
    } else if(path.section==5){
        NSArray *titles=@[@"组件诊断日志",@"复制完整诊断日志"]; NSArray *details=@[@"查看二进制索引、运行时组件、层级、交互与适配状态",@"复制当前页面与已记录页面的组件诊断日志"]; NSArray *symbols=@[@"list.bullet.rectangle",@"doc.on.doc"]; cell=[self baseCell:titles[path.row] detail:details[path.row] symbol:symbols[path.row]]; cell.selectionStyle=UITableViewCellSelectionStyleDefault; if(path.row==0) cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
    } else {
        cell=[self baseCell:path.row==0?@"恢复默认设置":@"关于 SodaGlass" detail:path.row==0?@"清除插件偏好并恢复初始状态":@"SodaGlass 1.0.25 · 汽水音乐 22.0.0" symbol:path.row==0?@"arrow.counterclockwise":@"info.circle"]; if(path.row==0){ cell.selectionStyle=UITableViewCellSelectionStyleDefault; cell.textLabel.textColor=UIColor.systemRedColor; }
    }
    if(!cell) cell=[self baseCell:@"" detail:nil symbol:@"circle"]; if(!cell.selectionStyle) cell.selectionStyle=UITableViewCellSelectionStyleNone; return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if(path.section==5 && path.row==0){
        UIWindow *w=self.hostWindow; if(!w) return;
        [self.navigationController pushViewController:SGDiagnosticsViewController(w) animated:YES];
    } else if(path.section==5 && path.row==1){ SGDiagnosticsCopy(self.hostWindow); }
    else if(path.section==6 && path.row==0){
        // A single accidental tap must not discard all user configuration.
        UIAlertController *confirmation=[UIAlertController alertControllerWithTitle:@"恢复默认设置"
            message:@"将清除 SodaGlass 的全部自定义配置，汽水音乐自身设置不会受到影响。"
            preferredStyle:UIAlertControllerStyleAlert];
        [confirmation addAction:[UIAlertAction actionWithTitle:@"取消"
            style:UIAlertActionStyleCancel handler:nil]];
        __weak typeof(self) weakSelf=self;
        [confirmation addAction:[UIAlertAction actionWithTitle:@"恢复默认"
            style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            __strong typeof(weakSelf) strongSelf=weakSelf;
            if (!strongSelf) return;
            NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
            for (NSString *key in defaults.dictionaryRepresentation.allKeys) {
                if ([key hasPrefix:SGPreferencePrefix]) [defaults removeObjectForKey:key];
            }
            SGThemeReset();
            if(strongSelf.hostWindow) SGSettingsRefresh(strongSelf.hostWindow);
            SGThemeRefresh();
            [strongSelf setupStudioHeader];
            [strongSelf.tableView reloadData];
        }]];
        [self presentViewController:confirmation animated:YES completion:nil];
    }
}
@end

UIViewController *SGSettingsViewController(UIWindow *hostWindow) {
    SGSettingsController *settings=[[SGSettingsController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    settings.hostWindow=hostWindow;
    return settings;
}
