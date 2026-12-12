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

static NSArray<NSString *> *SGComponentKeys(void) {
    return @[@"miniPlayer",@"miniControls",@"miniPlayPause",@"miniNext",@"miniExpand",@"miniCover",@"navigation",@"search",@"pageTabs",@"collect",
             @"libraryPlay",@"commentSort",@"profileActions",@"settingsRows",@"settingsSwitch",@"lyrics",@"comments",@"playTitle",@"listenVideo"];
}
static NSArray<NSString *> *SGComponentTitles(void) {
    return @[@"迷你播放器",@"未分类迷你播放器按钮",@"播放/暂停按钮",@"下一首按钮",@"展开播放器按钮",@"迷你播放器封面控件",@"顶部导航",@"发现页搜索",@"顶部分页标签",@"收藏按钮",
             @"个人页播放按钮",@"评论排序按钮",@"个人页快捷按钮",@"设置行",@"设置开关容器",@"歌词区域",@"评论区域",@"播放页标题栏",@"听视频页面"];
}
static NSArray<NSString *> *SGComponentDetails(void) {
    return @[@"BNPlayIndicatorView 独立玻璃容器",@"仅处理 action 暂未归类的原生 UIControl",@"按原生 action 识别 play/pause/togglePlay",@"按原生 action 识别 next/skip/forward",@"按原生 action 识别 open/present/expand/player",@"CircularSongCoverView 封面独立玻璃",@"MeNaviBar 原生导航材质",
             @"STDiscovery 搜索框材质",@"PageItemCell 分页按钮逐项玻璃化",@"BNCollectButton 独立玻璃化",
             @"LibraryCellPlayButton 独立玻璃化",@"CommentSortTypeSelectView 独立玻璃化",@"仅处理 MeNaviBar 内确认的小型按钮",@"SettingArrow/SwitchCell 行容器",@"SettingSwitchView 小型开关容器",
             @"ShortLyricCell 歌词表面",@"BNFeaturedCommentCell 评论表面",@"SongTabTitleView 标题表面",
             @"ListenVideoNestedCollectionView 页面容器"];
}
static NSArray<NSString *> *SGComponentSymbols(void) {
    return @[@"waveform",@"ellipsis.circle",@"playpause.fill",@"forward.end.fill",@"arrow.up.left.and.arrow.down.right",@"music.note",@"rectangle.topthird.inset.filled",@"magnifyingglass",@"rectangle.split.3x1",
             @"heart",@"play.square",@"arrow.up.arrow.down",@"person.crop.circle",@"list.bullet.rectangle",@"switch.2",@"quote.bubble",@"bubble.left.and.bubble.right",
             @"textformat",@"video"];
}

@interface SGSettingsController : UITableViewController
@property(nonatomic,weak) UIWindow *hostWindow;
@property(nonatomic,strong) UIButton *persistentCloseButton;
@end
@implementation SGSettingsController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"SodaGlass";
    self.view.backgroundColor=UIColor.systemGroupedBackgroundColor;
    self.tableView.backgroundColor=UIColor.systemGroupedBackgroundColor;
    self.tableView.separatorInset=UIEdgeInsetsMake(0,54,0,16);
    self.tableView.separatorColor=[UIColor.separatorColor colorWithAlphaComponent:.22];
    self.tableView.rowHeight=60.0;
    self.tableView.estimatedRowHeight=60.0;
    if (@available(iOS 15.0,*)) self.tableView.sectionHeaderTopPadding=10.0;

    UINavigationBarAppearance *nav=[UINavigationBarAppearance new];
    [nav configureWithDefaultBackground];
    nav.backgroundColor=UIColor.systemGroupedBackgroundColor;
    self.navigationController.navigationBar.standardAppearance=nav;
    self.navigationController.navigationBar.scrollEdgeAppearance=nav;
    self.navigationController.navigationBar.compactAppearance=nav;

    [self setupStudioHeader];
    [self updateNavigationControls];
    [self installPersistentCloseButton];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self updateNavigationControls];
    [self installPersistentCloseButton];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.persistentCloseButton) [self.view bringSubviewToFront:self.persistentCloseButton];
}

- (void)updateNavigationControls {
    BOOL pushed=(self.navigationController && self.navigationController.viewControllers.firstObject!=self);
    if (pushed) {
        self.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"chevron.left"]
                                                                               style:UIBarButtonItemStylePlain
                                                                              target:self
                                                                              action:@selector(close)];
        self.navigationItem.leftBarButtonItem.accessibilityLabel=@"返回";
    } else {
        self.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose
                                                                                           target:self
                                                                                           action:@selector(close)];
        self.navigationItem.leftBarButtonItem.accessibilityLabel=@"关闭";
    }
    self.navigationItem.rightBarButtonItem=nil;
}

- (void)installPersistentCloseButton {
    if (!self.isViewLoaded) return;
    if (!self.persistentCloseButton) {
        UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem];
        button.translatesAutoresizingMaskIntoConstraints=NO;
        UIImage *image=[UIImage systemImageNamed:@"chevron.left"];
        [button setImage:image forState:UIControlStateNormal];
        button.tintColor=UIColor.labelColor;
        button.backgroundColor=[UIColor.secondarySystemGroupedBackgroundColor colorWithAlphaComponent:0.96];
        button.layer.cornerRadius=18.0;
        button.layer.cornerCurve=kCACornerCurveContinuous;
        button.layer.borderWidth=0.5;
        button.layer.borderColor=[UIColor.separatorColor colorWithAlphaComponent:0.22].CGColor;
        button.accessibilityLabel=@"退出 SodaGlass";
        [button addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:button];
        [NSLayoutConstraint activateConstraints:@[
            [button.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:12.0],
            [button.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:8.0],
            [button.widthAnchor constraintEqualToConstant:36.0],
            [button.heightAnchor constraintEqualToConstant:36.0]
        ]];
        self.persistentCloseButton=button;
    }
    self.persistentCloseButton.hidden=NO;
    [self.view bringSubviewToFront:self.persistentCloseButton];
}

- (void)setupStudioHeader {
    CGFloat width=MAX(self.view.bounds.size.width, UIScreen.mainScreen.bounds.size.width);
    UIView *header=[[UIView alloc] initWithFrame:CGRectMake(0,0,width,104)];
    header.backgroundColor=UIColor.clearColor;

    UIView *content=[[UIView alloc] initWithFrame:CGRectMake(20,22,MAX(0,width-40),72)];
    content.autoresizingMask=UIViewAutoresizingFlexibleWidth;
    content.backgroundColor=UIColor.secondarySystemGroupedBackgroundColor;
    content.layer.cornerRadius=18.0;
    content.layer.cornerCurve=kCACornerCurveContinuous;

    UIImageView *icon=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"drop.fill"]];
    icon.tintColor=UIColor.systemBlueColor;
    icon.contentMode=UIViewContentModeScaleAspectFit;
    icon.frame=CGRectMake(16,18,34,34);
    [content addSubview:icon];

    UILabel *title=[[UILabel alloc] initWithFrame:CGRectMake(62,13,content.bounds.size.width-150,24)];
    title.autoresizingMask=UIViewAutoresizingFlexibleWidth;
    title.text=@"SodaGlass";
    title.textColor=UIColor.labelColor;
    title.font=[UIFont systemFontOfSize:18 weight:UIFontWeightSemibold];
    [content addSubview:title];

    UILabel *status=[[UILabel alloc] initWithFrame:CGRectMake(62,39,content.bounds.size.width-150,18)];
    status.autoresizingMask=UIViewAutoresizingFlexibleWidth;
    status.text=[NSString stringWithFormat:@"v%@ · %@",SGPluginVersion,SGPrefBool(@"SodaGlass.enabled",YES)?@"已启用":@"已停用"];
    status.textColor=UIColor.secondaryLabelColor;
    status.font=[UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
    [content addSubview:status];

    UISwitch *master=[UISwitch new];
    master.tag=0;
    master.on=SGPrefBool(@"SodaGlass.enabled",YES);
    [master addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
    master.center=CGPointMake(content.bounds.size.width-42,content.bounds.size.height/2.0);
    master.autoresizingMask=UIViewAutoresizingFlexibleLeftMargin;
    [content addSubview:master];

    [header addSubview:content];
    self.tableView.tableHeaderView=header;
}

- (void)close {
    void (^finish)(void)=^{ if(self.hostWindow) SGSettingsRefresh(self.hostWindow); SGThemeRefresh(); };
    if (self.navigationController && self.navigationController.viewControllers.firstObject!=self) {
        [self.navigationController popViewControllerAnimated:YES];
        finish();
    } else {
        [self dismissViewControllerAnimated:YES completion:finish];
    }
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 8; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section==0?4:section==1?10:section==2?9:section==3?7:section==4?5:section==5?3:section==6?2:2;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"总控与加载",@"界面独立控件",@"播放独立控件",@"玻璃参数",@"底栏标签",@"界面精简",@"诊断",@"维护"][section];
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if(section==0) return @"总开关关闭时所有玻璃效果停止；即时加载默认开启，用于动态标题和复用控件。";
    if(section==1) return @"这里的开关均对应已确认的宿主类，不使用模糊功能名。";
    if(section==2) return @"播放页按真实控件拆分，封面、控制按钮、歌词、评论和标题互不绑定。";
    if(section==4) return @"隐藏后剩余标签自动重排，至少保留一个入口。";
    if(section==5) return @"仅改变显示状态，不删除任何数据。";
    if(section==6) return @"诊断工具只读取运行时状态，不改变宿主数据。";
    return nil;
}
- (UITableViewCell *)baseCell:(NSString *)title detail:(NSString *)detail symbol:(NSString *)symbol {
    UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.textLabel.text=title; cell.detailTextLabel.text=detail; cell.detailTextLabel.numberOfLines=2;
    if(@available(iOS 13.0,*)){ cell.imageView.image=[UIImage systemImageNamed:symbol]; cell.imageView.tintColor=UIColor.systemBlueColor; }
    cell.backgroundColor=UIColor.secondarySystemGroupedBackgroundColor;
    cell.textLabel.font=[UIFont systemFontOfSize:16 weight:UIFontWeightRegular];
    cell.detailTextLabel.font=[UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
    cell.detailTextLabel.textColor=UIColor.secondaryLabelColor;
    UIView *selected=[UIView new];
    selected.backgroundColor=UIColor.tertiarySystemFillColor;
    cell.selectedBackgroundView=selected;
    return cell;
}
- (void)changed:(UISwitch *)sender {
    NSString *key=nil;
    if(sender.tag<3) key=@[@"SodaGlass.enabled",@"SodaGlass.tabTransparent",@"SodaGlass.experimentalProxy"][sender.tag];
    else if(sender.tag==99) key=@"SodaGlass.modulesEnabled";
    else if(sender.tag==90) key=@"SodaGlass.module.playback";
    else if(sender.tag==91) key=@"SodaGlass.module.buttons";
    else if(sender.tag==92) key=@"SodaGlass.module.navigation";
    else if(sender.tag==93) key=@"SodaGlass.module.search";
    else if(sender.tag==94) key=@"SodaGlass.instantGlass";
    else if(sender.tag>=500 && sender.tag<500+SGComponentKeys().count) key=[@"SodaGlass.component." stringByAppendingString:SGComponentKeys()[sender.tag-500]];
    else if(sender.tag>=300 && sender.tag<=302) key=@[@"SodaGlass.hide.bottom",@"SodaGlass.hide.coin",@"SodaGlass.hide.duration"][sender.tag-300];
    else if(sender.tag>=400 && sender.tag<405){ NSUInteger i=sender.tag-400; if(sender.on && SGSettingsVisibleTabs().count<=1){ sender.on=NO; return; } key=SGSettingsHideTabKey(i); }
    if(sender.tag==92) {
        [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"SodaGlass.module.navigation"];
        [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:@"SodaGlass.module.search"];
        if(self.hostWindow) SGSettingsRefresh(self.hostWindow);
        SGThemeRefresh();
        [self.tableView reloadData];
        return;
    }
    if(!key) return; [NSUserDefaults.standardUserDefaults setBool:sender.on forKey:key];
    if(self.hostWindow) SGSettingsRefresh(self.hostWindow); SGThemeRefresh(); [self.tableView reloadData];
}
- (void)parameter:(UIControl *)sender {
    if([sender isKindOfClass:UISegmentedControl.class]){
        NSString *key=sender.tag==210?@"SodaGlass.studioStyle":@"SodaGlass.material";
        [NSUserDefaults.standardUserDefaults setInteger:((UISegmentedControl *)sender).selectedSegmentIndex forKey:key];
        if(sender.tag==210) [self setupStudioHeader];
    } else if([sender isKindOfClass:UISlider.class]) {
        NSDictionary<NSNumber *,NSString *> *keys=@{
            @201:@"SodaGlass.globalRadius", @202:@"SodaGlass.globalAlpha",
            @220:@"SodaGlass.radius", @221:@"SodaGlass.alpha",
            @222:@"SodaGlass.inset", @223:@"SodaGlass.lift"
        };
        NSString *key=keys[@(sender.tag)];
        if(key) [NSUserDefaults.standardUserDefaults setFloat:((UISlider *)sender).value forKey:key];
    }
    if(self.hostWindow) SGSettingsRefresh(self.hostWindow); SGThemeRefresh();
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell=nil;
    if(path.section==0){
        NSArray *titles=@[@"全局液态玻璃",@"即时玻璃加载",@"底栏透明化",@"悬浮底栏玻璃"];
        NSArray *details=@[@"启用所有已确认组件的 Liquid Glass",@"动态标题和复用控件在布局时立即应用，不等待全局扫描",@"清理原始底栏底色并保留宿主布局",@"原生底栏整体玻璃 + 原始按钮 + 选中 Lens"];
        NSArray *symbols=@[@"sparkles",@"bolt.fill",@"rectangle.bottomthird.inset.filled",@"drop.fill"];
        cell=[self baseCell:titles[path.row] detail:details[path.row] symbol:symbols[path.row]];
        UISwitch *sw=[UISwitch new];
        if(path.row==0){ sw.tag=99; sw.on=SGPrefBool(@"SodaGlass.modulesEnabled",YES); }
        else if(path.row==1){ sw.tag=94; sw.on=SGPrefBool(@"SodaGlass.instantGlass",YES); }
        else if(path.row==2){ sw.tag=1; sw.on=SGPrefBool(@"SodaGlass.tabTransparent",YES); }
        else { sw.tag=2; sw.on=SGPrefBool(@"SodaGlass.experimentalProxy",YES); }
        [sw addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView=sw;
    } else if(path.section==1){
        NSArray<NSNumber *> *indices=@[@6,@7,@8,@9,@10,@11,@12,@13,@14,@0];
        NSUInteger componentIndex=indices[path.row].unsignedIntegerValue;
        cell=[self baseCell:SGComponentTitles()[componentIndex] detail:SGComponentDetails()[componentIndex] symbol:SGComponentSymbols()[componentIndex]];
        UISwitch *sw=[UISwitch new];
        sw.tag=500+componentIndex;
        sw.on=SGPrefBool([@"SodaGlass.component." stringByAppendingString:SGComponentKeys()[componentIndex]],YES);
        [sw addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView=sw;
    } else if(path.section==2){
        NSArray<NSNumber *> *indices=@[@2,@3,@4,@5,@1,@15,@16,@17,@18];
        NSUInteger componentIndex=indices[path.row].unsignedIntegerValue;
        cell=[self baseCell:SGComponentTitles()[componentIndex] detail:SGComponentDetails()[componentIndex] symbol:SGComponentSymbols()[componentIndex]];
        UISwitch *sw=[UISwitch new];
        sw.tag=500+componentIndex;
        sw.on=SGPrefBool([@"SodaGlass.component." stringByAppendingString:SGComponentKeys()[componentIndex]],YES);
        [sw addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView=sw;
    } else if(path.section==3){
        if(path.row==0){
            cell=[self baseCell:@"材质风格" detail:@"标准 / 通透 / 磨砂" symbol:@"circle.lefthalf.filled"];
            UISegmentedControl *seg=[[UISegmentedControl alloc] initWithItems:@[@"标准",@"通透",@"磨砂"]];
            seg.selectedSegmentIndex=MAX(0,MIN(2,[([NSUserDefaults.standardUserDefaults objectForKey:@"SodaGlass.material"]?:@2) integerValue]));
            [seg addTarget:self action:@selector(parameter:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView=seg;
        } else {
            NSArray *titles=@[@"全局圆角",@"全局不透明度",@"底栏玻璃圆角",@"底栏玻璃透明度",@"底栏水平边距",@"底栏上移高度"];
            NSArray *details=@[@"控制通用玻璃容器圆角",@"控制通用玻璃材质透明程度",@"直接对应 SodaGlass.radius",@"直接对应 SodaGlass.alpha",@"直接对应 SodaGlass.inset",@"直接对应 SodaGlass.lift"];
            NSArray *symbols=@[@"square.roundedbottom",@"circle.dotted",@"capsule",@"circle.lefthalf.filled",@"arrow.left.and.right",@"arrow.up"];
            NSArray *keys=@[@"SodaGlass.globalRadius",@"SodaGlass.globalAlpha",@"SodaGlass.radius",@"SodaGlass.alpha",@"SodaGlass.inset",@"SodaGlass.lift"];
            NSArray *defaults=@[@24,@1,@24,@1,@12,@4];
            NSArray *mins=@[@8,@0.4,@10,@0.4,@0,@0];
            NSArray *maxs=@[@48,@1,@36,@1,@30,@12];
            NSArray *tags=@[@201,@202,@220,@221,@222,@223];
            NSUInteger i=path.row-1;
            cell=[self baseCell:titles[i] detail:details[i] symbol:symbols[i]];
            UISlider *slider=[[UISlider alloc] initWithFrame:CGRectMake(0,0,140,36)];
            slider.tag=[tags[i] integerValue];
            slider.minimumValue=[mins[i] floatValue];
            slider.maximumValue=[maxs[i] floatValue];
            slider.value=SGPrefFloat(keys[i],[defaults[i] floatValue],slider.minimumValue,slider.maximumValue);
            slider.continuous=NO;
            [slider addTarget:self action:@selector(parameter:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView=slider;
        }
    } else if(path.section==4){
        NSArray *titles=@[@"隐藏发现",@"隐藏听抖音",@"隐藏音乐",@"隐藏福利",@"隐藏我的"];
        cell=[self baseCell:titles[path.row] detail:@"隐藏后其余标签自动重排" symbol:@"rectangle.bottomthird.inset.filled"];
        UISwitch *sw=[UISwitch new];
        sw.tag=400+path.row;
        sw.on=SGPrefBool(SGSettingsHideTabKey(path.row),NO);
        sw.enabled=sw.on||SGSettingsVisibleTabs().count>1;
        [sw addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView=sw;
    } else if(path.section==5){
        NSArray *titles=@[@"隐藏整个底栏",@"隐藏金币挂件",@"隐藏听歌时长卡片"];
        NSArray *symbols=@[@"rectangle.slash",@"dollarsign.circle",@"clock"];
        cell=[self baseCell:titles[path.row] detail:@"可随时恢复" symbol:symbols[path.row]];
        UISwitch *sw=[UISwitch new];
        sw.tag=300+path.row;
        sw.on=SGPrefBool(@[@"SodaGlass.hide.bottom",@"SodaGlass.hide.coin",@"SodaGlass.hide.duration"][path.row],NO);
        [sw addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView=sw;
    } else if(path.section==6){
        NSArray *titles=@[@"页面交互与功能键状态",@"复制完整诊断日志"];
        NSArray *details=@[@"查看五标签点击转发、UIControl action、动态标题、收藏/播放/评论排序等识别状态",@"复制当前页面与已记录页面的组件诊断日志"];
        NSArray *symbols=@[@"list.bullet.rectangle",@"doc.on.doc"];
        cell=[self baseCell:titles[path.row] detail:details[path.row] symbol:symbols[path.row]];
        cell.selectionStyle=UITableViewCellSelectionStyleDefault;
        if(path.row==0) cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
    } else {
        cell=[self baseCell:path.row==0?@"恢复默认设置":@"关于 SodaGlass"
                    detail:path.row==0?@"清除插件偏好并恢复初始状态":@"SodaGlass 1.0.25 · 汽水音乐 22.0.0"
                    symbol:path.row==0?@"arrow.counterclockwise":@"info.circle"];
        if(path.row==0){ cell.selectionStyle=UITableViewCellSelectionStyleDefault; cell.textLabel.textColor=UIColor.systemRedColor; }
    }
    if(!cell) cell=[self baseCell:@"" detail:nil symbol:@"circle"];
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if(path.section==6 && path.row==0){
        UIWindow *w=self.hostWindow; if(!w) return;
        [self.navigationController pushViewController:SGDiagnosticsViewController(w) animated:YES];
    } else if(path.section==6 && path.row==1){ SGDiagnosticsCopy(self.hostWindow); }
    else if(path.section==7 && path.row==0){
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
