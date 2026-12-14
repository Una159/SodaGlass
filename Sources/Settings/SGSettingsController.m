#import "SGSettingsController.h"
#import "../Core/SGCore.h"
#import "../Diagnostics/SGDiagnostics.h"
#import "../../SGTheme.h"
#ifndef SG_BUILD_REV
#define SG_BUILD_REV "unknown"
#endif
#ifndef SG_BUILD_RUN
#define SG_BUILD_RUN "local"
#endif

static SGSettingsRefreshHandler SGRefreshHandler;
static SGSettingsVisibleTabsProvider SGVisibleTabsProvider;
static SGSettingsHideTabKeyProvider SGHideTabKeyProvider;
static SGSettingsCompatibilityProvider SGCompatibilityProvider;

void SGSettingsConfigureRuntime(SGSettingsRefreshHandler refreshHandler,
                                SGSettingsVisibleTabsProvider visibleTabsProvider,
                                SGSettingsHideTabKeyProvider hideTabKeyProvider,
                                SGSettingsCompatibilityProvider compatibilityProvider) {
    SGRefreshHandler=[refreshHandler copy];
    SGVisibleTabsProvider=[visibleTabsProvider copy];
    SGHideTabKeyProvider=[hideTabKeyProvider copy];
    SGCompatibilityProvider=[compatibilityProvider copy];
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


static NSUInteger SGEnabledComponentCount(void) {
    NSUInteger count=0;
    for (NSString *key in SGComponentKeys())
        if (SGPrefBool([@"SodaGlass.component." stringByAppendingString:key],YES)) count++;
    return count;
}
static NSString *SGHostVersion(void) {
    NSString *v=NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"];
    return [v isKindOfClass:NSString.class] && v.length ? v : @"未知";
}

// Diagnostic rows share a short-lived read-only snapshot instead of repeatedly
// requesting runtime state during table scrolling.
static NSDictionary<NSString *,id> *SGCachedHealthSnapshot;
static NSTimeInterval SGHealthSnapshotTime;
static NSDictionary<NSString *,id> *SGAdapterHealthSnapshot(void) {
    NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
    if (SGCachedHealthSnapshot && now-SGHealthSnapshotTime<2.0) return SGCachedHealthSnapshot;
    NSDictionary *snapshot=SGCompatibilityProvider ? SGCompatibilityProvider() : nil;
    SGCachedHealthSnapshot=[snapshot isKindOfClass:NSDictionary.class] ? [snapshot copy] : @{};
    SGHealthSnapshotTime=now;
    return SGCachedHealthSnapshot;
}
static NSString *SGAdapterHealthSummary(void) {
    NSString *name=SGAdapterHealthSnapshot()[@"stateName"];
    return [name isKindOfClass:NSString.class] && name.length ? name : @"Unavailable";
}
static NSString *SGCompatibilityLevel(void) {
    if (![SGHostVersion() isEqualToString:@"22.0.0"]) return @"未验证宿主版本";
    if (![SGAdapterHealthSummary() isEqualToString:@"Healthy"]) return @"结构检查中";
    return @"Runtime Verified · Soda22";
}
static BOOL SGProtectionMode(void) {
    id runtime=SGAdapterHealthSnapshot()[@"protectionMode"];
    if ([runtime isKindOfClass:NSNumber.class]) return [runtime boolValue];
    NSString *state=SGAdapterHealthSummary();
    return ![SGHostVersion() isEqualToString:@"22.0.0"] ||
           [state isEqualToString:@"Degraded"] || [state isEqualToString:@"Unsupported"];
}
static NSString *SGValidationStage(void) {
    if (![SGHostVersion() isEqualToString:@"22.0.0"]) return @"Unsupported / Unverified";
    if ([SGAdapterHealthSummary() isEqualToString:@"Healthy"]) return @"Runtime verified · awaiting device acceptance";
    if ([SGAdapterHealthSummary() isEqualToString:@"Waiting"]) return @"Build verified · waiting for host";
    return @"Protection mode";
}
static NSString *SGDeviceAcceptanceSummary(void) {
    BOOL host=[SGHostVersion() isEqualToString:@"22.0.0"];
    BOOL healthy=[SGAdapterHealthSummary() isEqualToString:@"Healthy"];
    BOOL protectedMode=SGProtectionMode();
    NSUInteger automatic=(host?1:0)+(healthy?1:0)+(!protectedMode?1:0);
    return [NSString stringWithFormat:@"自动检查 %lu/3 · 视觉/交互 4 项待真机确认",
            (unsigned long)automatic];
}
static NSString *SGDeviceAcceptanceDetail(void) {
    BOOL host=[SGHostVersion() isEqualToString:@"22.0.0"];
    BOOL healthy=[SGAdapterHealthSummary() isEqualToString:@"Healthy"];
    BOOL protectedMode=SGProtectionMode();
    return [NSString stringWithFormat:@"宿主 %@ · Adapter %@ · 保护 %@ · 待确认：底栏/导航搜索/迷你播放器/播放页交互",
            host?@"✓":@"✗",healthy?@"✓":@"…",protectedMode?@"已启用":@"✓"];
}
static NSArray<NSString *> *SGManagedPreferenceKeys(void) {
    NSMutableArray<NSString *> *keys=[NSMutableArray arrayWithArray:@[
        @"SodaGlass.enabled",@"SodaGlass.modulesEnabled",@"SodaGlass.instantGlass",
        @"SodaGlass.tabTransparent",@"SodaGlass.experimentalProxy",
        @"SodaGlass.module.playback",@"SodaGlass.module.buttons",@"SodaGlass.module.navigation",@"SodaGlass.module.search",
        @"SodaGlass.migration.nativeGlassDefault.v1",
        @"SodaGlass.material",@"SodaGlass.globalRadius",@"SodaGlass.globalAlpha",
        @"SodaGlass.radius",@"SodaGlass.alpha",@"SodaGlass.inset",@"SodaGlass.lift",
        @"SodaGlass.hide.bottom",@"SodaGlass.hide.coin",@"SodaGlass.hide.duration"
    ]];
    for (NSString *key in SGComponentKeys()) [keys addObject:[@"SodaGlass.component." stringByAppendingString:key]];
    for (NSUInteger i=0;i<5;i++) [keys addObject:SGSettingsHideTabKey(i)];
    return keys;
}
static NSDictionary *SGExportConfiguration(void) {
    NSMutableDictionary *prefs=[NSMutableDictionary dictionary];
    NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
    for (NSString *key in SGManagedPreferenceKeys()) {
        id value=[defaults objectForKey:key];
        if ([value isKindOfClass:NSNumber.class]) prefs[key]=value;
    }
    return @{
        @"schema": @1,
        @"plugin": @"SodaGlass",
        @"pluginVersion": SGPluginVersion ?: @"",
        @"hostVersion": SGHostVersion(),
        @"preferences": prefs
    };
}
static NSString *SGConfigurationJSON(void) {
    NSData *data=[NSJSONSerialization dataWithJSONObject:SGExportConfiguration() options:NSJSONWritingPrettyPrinted error:nil];
    return data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
}
static NSUInteger SGImportConfiguration(NSString *json) {
    NSData *data=[json dataUsingEncoding:NSUTF8StringEncoding];
    if (!data || data.length>65536) return 0;
    NSDictionary *root=[NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![root isKindOfClass:NSDictionary.class] || ![root[@"plugin"] isEqual:@"SodaGlass"] || ![root[@"schema"] isEqual:@1]) return 0;
    NSDictionary *prefs=root[@"preferences"];
    if (![prefs isKindOfClass:NSDictionary.class]) return 0;
    NSSet *allowed=[NSSet setWithArray:SGManagedPreferenceKeys()];
    NSDictionary *ranges=@{@"SodaGlass.material":@[@0,@2],@"SodaGlass.globalRadius":@[@8,@48],@"SodaGlass.globalAlpha":@[@0.4,@1],@"SodaGlass.radius":@[@10,@36],@"SodaGlass.alpha":@[@0.4,@1],@"SodaGlass.inset":@[@0,@30],@"SodaGlass.lift":@[@0,@12]};
    NSMutableDictionary<NSString *,NSNumber *> *validated=[NSMutableDictionary dictionary];
    for (NSString *key in prefs) {
        id value=prefs[key];
        if (![allowed containsObject:key] || ![value isKindOfClass:NSNumber.class]) continue;
        NSArray *range=ranges[key];
        double number=[value doubleValue];
        if (range) {
            if (!(number >= [range[0] doubleValue] && number <= [range[1] doubleValue])) continue;
            if ([key isEqualToString:@"SodaGlass.material"] && number != [value integerValue]) continue;
        } else if (number!=0 && number!=1) continue;
        validated[key]=value;
    }
    // Validate the combined tab configuration before changing any preferences.
    NSUInteger visible=0;
    NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
    for (NSUInteger i=0;i<5;i++) {
        NSString *key=SGSettingsHideTabKey(i);
        NSNumber *candidate=validated[key];
        BOOL hidden=candidate ? candidate.boolValue : [defaults boolForKey:key];
        if (!hidden) visible++;
    }
    if (!visible) return 0;
    for (NSString *key in validated) [defaults setObject:validated[key] forKey:key];
    return validated.count;
}

@interface SGSettingsController : UITableViewController <UISearchResultsUpdating>
@property(nonatomic,weak) UIWindow *hostWindow;
@property(nonatomic,strong) NSNumber *detailSection;
@property(nonatomic,strong) NSMutableDictionary<NSNumber *,UILabel *> *parameterValueLabels;
@end
@implementation SGSettingsController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.parameterValueLabels=[NSMutableDictionary dictionary];
    self.title=self.detailSection ? [self sectionNames][self.detailSection.integerValue] : @"SodaGlass";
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

    if (!self.detailSection) {
        UISearchController *search=[[UISearchController alloc] initWithSearchResultsController:nil];
        search.obscuresBackgroundDuringPresentation=NO;
        search.searchBar.placeholder=@"搜索插件设置";
        search.searchResultsUpdater=self;
        self.navigationItem.searchController=search;
        self.navigationItem.hidesSearchBarWhenScrolling=NO;
        self.definesPresentationContext=YES;
    }
    // UIKit owns interactive pop for pushed settings pages. The root has no
    // navigation predecessor, so provide a separate edge gesture to close it.
    if (!self.detailSection) {
        UIScreenEdgePanGestureRecognizer *edge=[[UIScreenEdgePanGestureRecognizer alloc] initWithTarget:self action:@selector(handleRootEdgeSwipe:)];
        edge.edges=UIRectEdgeLeft;
        [self.view addGestureRecognizer:edge];
    }
    [self setupStudioHeader];
    [self updateNavigationControls];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    SGCachedHealthSnapshot=nil;
    // Returning from a child must not rebuild the Auto Layout header or
    // synchronously reload all settings/diagnostic rows during the pop animation.
    [self.navigationController setNavigationBarHidden:NO animated:NO];
    self.navigationController.interactivePopGestureRecognizer.enabled=YES;
    [self updateNavigationControls];
}

- (void)handleRootEdgeSwipe:(UIScreenEdgePanGestureRecognizer *)gesture {
    if (gesture.state!=UIGestureRecognizerStateEnded) return;
    if (self.navigationController.topViewController!=self) return;
    CGPoint translation=[gesture translationInView:self.view];
    CGPoint velocity=[gesture velocityInView:self.view];
    if (translation.x>90.0 || (translation.x>35.0 && velocity.x>350.0)) [self close];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    [self.tableView reloadData];
}

- (NSArray<NSNumber *> *)visibleRootIndicesForSection:(NSInteger)section {
    NSArray<NSNumber *> *indices=section==0?@[@0,@1,@2,@3,@4,@5]:section==1?@[@9,@13,@10,@11,@14,@12,@6,@15,@7]:@[@8];
    NSString *query=[self.navigationItem.searchController.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!query.length) return indices;
    NSMutableArray<NSNumber *> *filtered=[NSMutableArray array];
    NSArray<NSString *> *names=[self sectionNames];
    for (NSNumber *index in indices) {
        BOOL match=[names[index.integerValue] localizedStandardContainsString:query];
        if (!match && (index.integerValue==1 || index.integerValue==2)) {
            NSArray<NSNumber *> *components=index.integerValue==1 ? @[@6,@7,@8,@9,@10,@11,@12,@13,@14,@0] : @[@2,@3,@4,@5,@1,@15,@16,@17,@18];
            NSArray<NSString *> *titles=SGComponentTitles();
            for (NSNumber *component in components) {
                if ([titles[component.unsignedIntegerValue] localizedStandardContainsString:query]) { match=YES; break; }
            }
        }
        if (match) [filtered addObject:index];
    }
    return filtered;
}

- (void)updateNavigationControls {
    BOOL pushed=(self.navigationController && self.navigationController.viewControllers.firstObject!=self);
    if (pushed && self.detailSection) {
        // Use UIKit's back item so the navigation controller retains its native interactive pop gesture.
        self.navigationItem.leftBarButtonItem=nil;
        self.navigationItem.hidesBackButton=NO;
    } else if (pushed) {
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

- (void)setupStudioHeader {
    if (self.detailSection) return;
    CGFloat width=MAX(1,self.tableView.bounds.size.width);
    UIView *header=[[UIView alloc] initWithFrame:CGRectMake(0,0,width,166)];
    header.backgroundColor=UIColor.clearColor;
    UILabel *title=[UILabel new];
    title.text=@"SodaGlass";
    title.font=[UIFont preferredFontForTextStyle:UIFontTextStyleLargeTitle];
    title.adjustsFontForContentSizeCategory=YES;
    title.textColor=UIColor.labelColor;
    UILabel *version=[UILabel new];
    version.text=[NSString stringWithFormat:@"Version %@",SGPluginVersion];
    version.font=[UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    version.textColor=UIColor.secondaryLabelColor;
    UILabel *author=[UILabel new];
    author.text=@"Developed by Una159";
    author.font=[UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    author.textColor=UIColor.secondaryLabelColor;
    for (UILabel *label in @[title,version,author]) {
        label.textAlignment=NSTextAlignmentCenter;
        label.adjustsFontForContentSizeCategory=YES;
    }
    UIStackView *identity=[[UIStackView alloc] initWithArrangedSubviews:@[title,version,author]];
    identity.axis=UILayoutConstraintAxisVertical;
    identity.spacing=3;
    identity.translatesAutoresizingMaskIntoConstraints=NO;
    UILabel *masterLabel=[UILabel new];
    masterLabel.text=@"启用 SodaGlass";
    masterLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    UISwitch *master=[UISwitch new];
    master.tag=0;
    master.on=SGPrefBool(@"SodaGlass.enabled",YES);
    [master addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
    UIStackView *controls=[[UIStackView alloc] initWithArrangedSubviews:@[masterLabel,master]];
    controls.alignment=UIStackViewAlignmentCenter;
    controls.distribution=UIStackViewDistributionEqualSpacing;
    controls.translatesAutoresizingMaskIntoConstraints=NO;
    [header addSubview:identity];
    [header addSubview:controls];
    [NSLayoutConstraint activateConstraints:@[
        [identity.topAnchor constraintEqualToAnchor:header.topAnchor constant:12],
        [identity.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:20],
        [identity.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-20],
        [controls.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:32],
        [controls.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-32],
        [controls.topAnchor constraintEqualToAnchor:identity.bottomAnchor constant:18],
        [controls.bottomAnchor constraintEqualToAnchor:header.bottomAnchor constant:-12]
    ]];
    CGFloat height=[header systemLayoutSizeFittingSize:CGSizeMake(width,UILayoutFittingCompressedSize.height)
                         withHorizontalFittingPriority:UILayoutPriorityRequired
                               verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height;
    header.frame=CGRectMake(0,0,width,MAX(166,height));
    self.tableView.tableHeaderView=header;
}

- (void)close {
    if (self.detailSection) {
        [self.view endEditing:YES];
        [self.navigationController popViewControllerAnimated:YES];
        return;
    }
    void (^finish)(void)=^{ if(self.hostWindow) SGSettingsRefresh(self.hostWindow); SGThemeRefresh(); };
    if (self.navigationController && self.navigationController.viewControllers.firstObject!=self) {
        UINavigationController *navigation=self.navigationController;
        [navigation popViewControllerAnimated:YES];
        id<UIViewControllerTransitionCoordinator> coordinator=navigation.transitionCoordinator;
        BOOL scheduled=coordinator && [coordinator animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
            if (!context.isCancelled) dispatch_async(dispatch_get_main_queue(),finish);
        }];
        if (!scheduled) dispatch_async(dispatch_get_main_queue(),finish);
    } else {
        [self dismissViewControllerAnimated:YES completion:finish];
    }
}

- (NSArray<NSString *> *)sectionNames { return @[@"运行与加载",@"界面组件",@"播放组件",@"外观参数",@"底栏标签",@"界面精简",@"运行诊断",@"配置管理",@"关于",@"生命周期管理",@"兼容性管理",@"异常保护",@"功能自检",@"性能管理",@"实验性功能",@"日志管理"]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.detailSection ? 1 : 3; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (!self.detailSection) return [self visibleRootIndicesForSection:section].count;
    section=self.detailSection.integerValue;
    if (section>=9) return (section==9 || section==15)?2:1;
    return section==0?4:section==1?10:section==2?9:section==3?7:section==4?5:section==5?3:section==6?7:section==7?4:7;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (!self.detailSection) return @[@"功能设置",@"高级功能",@"关于与支持"][section];
    return [self sectionNames][self.detailSection.integerValue];
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (!self.detailSection) return nil;
    section=self.detailSection.integerValue;
    if(section==0) return @"总开关关闭时所有玻璃效果停止；即时加载默认开启，用于动态标题和复用控件。";
    if(section==1) return @"这里的开关均对应已确认的宿主类，不使用模糊功能名。";
    if(section==2) return @"播放页按真实控件拆分，封面、控制按钮、歌词、评论和标题互不绑定。";
    if(section==4) return @"隐藏后剩余标签自动重排，至少保留一个入口。";
    if(section==5) return @"仅改变显示状态，不删除任何数据。";
    if(section==6) return @"运行状态为只读信息；诊断工具不会修改宿主数据。";
    if(section==7) return @"导入仅接受 SodaGlass 白名单配置，不写入汽水音乐自身偏好。";
    return nil;
}
- (UITableViewCell *)baseCell:(NSString *)title detail:(NSString *)detail symbol:(NSString *)symbol {
    static NSString * const reuseID=@"SGSettingsSubtitle";
    UITableViewCell *cell=[self.tableView dequeueReusableCellWithIdentifier:reuseID];
    if (!cell) {
        cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuseID];
        UIView *selected=[UIView new];
        selected.backgroundColor=UIColor.tertiarySystemFillColor;
        cell.selectedBackgroundView=selected;
    }
    cell.accessoryView=nil;
    cell.accessoryType=UITableViewCellAccessoryNone;
    cell.selectionStyle=UITableViewCellSelectionStyleDefault;
    cell.textLabel.textColor=UIColor.labelColor;
    cell.textLabel.text=title; cell.detailTextLabel.text=detail; cell.detailTextLabel.numberOfLines=2;
    if(@available(iOS 13.0,*)){ cell.imageView.image=[UIImage systemImageNamed:symbol]; cell.imageView.tintColor=[UIColor colorWithRed:0.98 green:0.22 blue:0.36 alpha:1.0]; }
    cell.backgroundColor=UIColor.secondarySystemGroupedBackgroundColor;
    cell.textLabel.font=[UIFont systemFontOfSize:16 weight:UIFontWeightRegular];
    cell.detailTextLabel.font=[UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
    cell.detailTextLabel.textColor=UIColor.secondaryLabelColor;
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
    if(self.hostWindow) SGSettingsRefresh(self.hostWindow); SGThemeRefresh(); [self setupStudioHeader]; [self.tableView reloadData];
}
- (NSString *)formattedParameterValue:(UISlider *)slider {
    if (slider.tag==202 || slider.tag==221)
        return [NSString stringWithFormat:@"%.0f%%",slider.value*100.0];
    if (slider.tag==222 || slider.tag==223 || slider.tag==201 || slider.tag==220)
        return [NSString stringWithFormat:@"%.0f pt",slider.value];
    return [NSString stringWithFormat:@"%.1f",slider.value];
}
- (void)refreshParameterValue:(UISlider *)slider {
    UILabel *label=self.parameterValueLabels[@(slider.tag)];
    if (label) label.text=[self formattedParameterValue:slider];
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
        [self refreshParameterValue:(UISlider *)sender];
    }
    if(self.hostWindow) SGSettingsRefresh(self.hostWindow); SGThemeRefresh();
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    if (!self.detailSection) {
        NSInteger index=[self visibleRootIndicesForSection:path.section][path.row].integerValue;
        NSArray *symbols=@[@"sparkles",@"square.grid.2x2",@"music.note",@"paintbrush",@"rectangle.bottomthird.inset.filled",@"eye.slash",@"waveform.path.ecg",@"folder",@"info.circle",@"clock",@"checkmark.shield",@"exclamationmark.shield",@"checklist",@"speedometer",@"flask",@"doc.text"];
        UITableViewCell *entry=[self baseCell:[self sectionNames][index] detail:nil symbol:symbols[index]];
        entry.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
        return entry;
    }
    path=[NSIndexPath indexPathForRow:path.row inSection:self.detailSection.integerValue];
    if(path.section==15) path=[NSIndexPath indexPathForRow:path.row+5 inSection:6];
    if(path.section==13 || path.section==14) {
        BOOL performance=path.section==13;
        UITableViewCell *entry=[self baseCell:performance?@"即时玻璃加载":@"悬浮底栏玻璃" detail:performance?@"控制已有即时加载策略":@"使用已有悬浮底栏配置，与运行设置同步" symbol:performance?@"bolt.fill":@"capsule"];
        UISwitch *sw=[UISwitch new];
        sw.tag=performance?94:2;
        sw.on=SGPrefBool(performance?@"SodaGlass.instantGlass":@"SodaGlass.experimentalProxy",YES);
        [sw addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
        entry.accessoryView=sw;
        entry.selectionStyle=UITableViewCellSelectionStyleNone;
        return entry;
    }
    if(path.section>=9) {
        NSInteger row=path.section==9?0:path.section==10?1:path.section==11?4:3;
        if(path.section==9 && path.row==1) {
            UITableViewCell *state=[self baseCell:@"总开关配置" detail:SGPrefBool(@"SodaGlass.enabled",YES)?@"已开启 · 不代表全部组件已生效":@"已关闭" symbol:@"power"];
            state.selectionStyle=UITableViewCellSelectionStyleNone;
            return state;
        }
        path=[NSIndexPath indexPathForRow:row inSection:6];
    }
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
            cell=[self baseCell:@"材质风格" detail:@"原生玻璃（默认） / 通透玻璃 / UIKit 磨砂回退" symbol:@"circle.lefthalf.filled"];
            UISegmentedControl *seg=[[UISegmentedControl alloc] initWithItems:@[@"原生",@"通透",@"磨砂"]];
            seg.selectedSegmentIndex=MAX(0,MIN(2,[([NSUserDefaults.standardUserDefaults objectForKey:@"SodaGlass.material"]?:@0) integerValue]));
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
            UIView *accessory=[[UIView alloc] initWithFrame:CGRectMake(0,0,170,44)];
            UISlider *slider=[[UISlider alloc] initWithFrame:CGRectMake(0,0,128,44)];
            slider.tag=[tags[i] integerValue];
            slider.minimumValue=[mins[i] floatValue];
            slider.maximumValue=[maxs[i] floatValue];
            slider.value=SGPrefFloat(keys[i],[defaults[i] floatValue],slider.minimumValue,slider.maximumValue);
            slider.continuous=NO;
            [slider addTarget:self action:@selector(parameter:) forControlEvents:UIControlEventValueChanged];
            UILabel *value=[[UILabel alloc] initWithFrame:CGRectMake(132,0,38,44)];
            value.font=[UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightMedium];
            value.textColor=UIColor.secondaryLabelColor;
            value.textAlignment=NSTextAlignmentRight;
            [accessory addSubview:slider];
            [accessory addSubview:value];
            self.parameterValueLabels[@(slider.tag)]=value;
            [self refreshParameterValue:slider];
            cell.accessoryView=accessory;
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
        if(path.row==0){
            NSString *detail=[NSString stringWithFormat:@"组件 %lu/%lu · 即时加载 %@ · 宿主 %@",
                              (unsigned long)SGEnabledComponentCount(),(unsigned long)SGComponentKeys().count,
                              SGPrefBool(@"SodaGlass.instantGlass",YES)?@"开启":@"关闭",SGHostVersion()];
            cell=[self baseCell:@"当前运行状态" detail:detail symbol:@"checkmark.circle"];
            cell.selectionStyle=UITableViewCellSelectionStyleNone;
        } else if(path.row==1){
            cell=[self baseCell:@"兼容等级"
                        detail:[NSString stringWithFormat:@"%@ · %@",SGCompatibilityLevel(),SGValidationStage()]
                        symbol:@"checkmark.shield"];
            cell.selectionStyle=UITableViewCellSelectionStyleNone;
        } else if(path.row==2){
            cell=[self baseCell:@"Adapter 健康状态"
                        detail:[NSString stringWithFormat:@"Soda22 · %@ · %@",SGAdapterHealthSummary(),SGProtectionMode()?
                                ([SGAdapterHealthSnapshot()[@"protectionReason"] isKindOfClass:NSString.class] ? SGAdapterHealthSnapshot()[@"protectionReason"] : @"保护模式已启用"):@"正常运行"]
                        symbol:SGProtectionMode()?@"exclamationmark.shield":@"waveform.path.ecg"];
            cell.selectionStyle=UITableViewCellSelectionStyleNone;
        } else if(path.row==3){
            cell=[self baseCell:@"真机验收准备"
                        detail:[NSString stringWithFormat:@"%@\n%@",SGDeviceAcceptanceSummary(),SGDeviceAcceptanceDetail()]
                        symbol:@"checklist"];
            cell.detailTextLabel.numberOfLines=3;
            cell.selectionStyle=UITableViewCellSelectionStyleNone;
        } else if(path.row==4){
            NSDictionary *snapshot=SGAdapterHealthSnapshot();
            NSString *transition=snapshot[@"protectionTransition"];
            NSNumber *enters=snapshot[@"protectionEnterCount"], *exits=snapshot[@"protectionExitCount"];
            NSString *pending=snapshot[@"pendingState"];
            NSNumber *passes=snapshot[@"pendingPasses"], *required=snapshot[@"normalConfirmationPasses"];
            NSString *stabilization=([pending isKindOfClass:NSString.class] && ![pending isEqualToString:@"none"])
                ? [NSString stringWithFormat:@" · 确认中 %@ %@/%@",pending,passes ?: @0,required ?: @0] : @"";
            NSString *detail=[NSString stringWithFormat:@"进入 %@ 次 · 恢复 %@ 次 · %@%@",
                              enters ?: @0,exits ?: @0,
                              [transition isKindOfClass:NSString.class] && transition.length ? transition : @"暂无切换记录",
                              stabilization];
            cell=[self baseCell:@"保护与恢复记录" detail:detail symbol:@"arrow.triangle.2.circlepath"];
            cell.selectionStyle=UITableViewCellSelectionStyleNone;
        } else {
            NSArray *titles=@[@"页面交互与功能键状态",@"复制完整诊断日志"];
            NSArray *details=@[@"查看五标签点击转发、UIControl action、动态标题、收藏/播放/评论排序等识别状态",@"复制当前页面与已记录页面的组件诊断日志"];
            NSArray *symbols=@[@"list.bullet.rectangle",@"doc.on.doc"];
            NSUInteger i=path.row-5;
            cell=[self baseCell:titles[i] detail:details[i] symbol:symbols[i]];
            cell.selectionStyle=UITableViewCellSelectionStyleDefault;
            if(path.row==5) cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
        }
    } else if(path.section==7){
        NSArray *titles=@[@"复制配置 JSON",@"从剪贴板导入配置",@"重置外观参数",@"恢复全部默认设置"];
        NSArray *details=@[@"导出当前 SodaGlass 白名单配置",@"验证 JSON 后只导入插件自身偏好",@"保留功能开关，仅恢复材质、圆角、透明度与底栏几何",@"清除全部 SodaGlass 自定义配置"];
        NSArray *symbols=@[@"square.and.arrow.up",@"square.and.arrow.down",@"paintbrush",@"arrow.counterclockwise"];
        cell=[self baseCell:titles[path.row] detail:details[path.row] symbol:symbols[path.row]];
        cell.selectionStyle=UITableViewCellSelectionStyleDefault;
        if(path.row>=2) cell.textLabel.textColor=path.row==3?UIColor.systemRedColor:UIColor.labelColor;
    } else {
        NSArray *titles=@[@"关于 SodaGlass",@"兼容性",@"构建信息",@"项目维护者",@"开源项目",@"开源许可证",@"问题反馈"];
        NSArray *details=@[[NSString stringWithFormat:@"版本 %@ · Liquid Glass",SGPluginVersion],
                           [NSString stringWithFormat:@"当前宿主 %@ · iOS %@",SGHostVersion(),UIDevice.currentDevice.systemVersion],
                           [NSString stringWithFormat:@"Build %s · Commit %s",SG_BUILD_RUN,SG_BUILD_REV],
                           @"Una159",
                           @"Una159/SodaGlass",
                           @"MIT · 查看仓库许可声明",
                           @"GitHub Issues"];
        NSArray *symbols=@[@"info.circle",@"checkmark.shield",@"hammer",@"person.crop.circle",@"link",@"doc.text",@"bubble.left"];
        cell=[self baseCell:titles[path.row] detail:details[path.row] symbol:symbols[path.row]];
        BOOL link=path.row>=4;
        cell.selectionStyle=link?UITableViewCellSelectionStyleDefault:UITableViewCellSelectionStyleNone;
        if(link) cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
    }
    if(!cell) cell=[self baseCell:@"" detail:nil symbol:@"circle"];
    return cell;
}
- (void)refreshAfterConfigurationChange {
    if(self.hostWindow) SGSettingsRefresh(self.hostWindow);
    SGThemeRefresh();
    [self setupStudioHeader];
    [self.tableView reloadData];
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (!self.detailSection) {
        NSInteger index=[self visibleRootIndicesForSection:path.section][path.row].integerValue;
        SGSettingsController *child=[[SGSettingsController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        child.detailSection=@(index);
        child.hostWindow=self.hostWindow;
        [self.navigationController pushViewController:child animated:YES];
        return;
    }
    path=[NSIndexPath indexPathForRow:path.row inSection:self.detailSection.integerValue];
    if(path.section==15) path=[NSIndexPath indexPathForRow:path.row+5 inSection:6];
    if(path.section>=9) return;
    if(path.section==8 && path.row>=4){
        NSArray *links=@[@"https://github.com/Una159/SodaGlass",@"https://github.com/Una159/SodaGlass/blob/main/LICENSE",@"https://github.com/Una159/SodaGlass/issues"];
        NSURL *url=[NSURL URLWithString:links[path.row-4]];
        [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
    } else if(path.section==6 && path.row==5){
        UIWindow *w=self.hostWindow; if(!w) return;
        [self.navigationController pushViewController:SGDiagnosticsViewController(w) animated:YES];
    } else if(path.section==6 && path.row==6){
        SGDiagnosticsCopy(self.hostWindow);
    } else if(path.section==7 && path.row==0){
        NSString *json=SGConfigurationJSON();
        if(json.length) UIPasteboard.generalPasteboard.string=json;
        UIAlertController *a=[UIAlertController alertControllerWithTitle:@"配置已复制" message:@"SodaGlass 配置 JSON 已复制到剪贴板。" preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
    } else if(path.section==7 && path.row==1){
        NSString *json=UIPasteboard.generalPasteboard.string;
        NSUInteger applied=SGImportConfiguration(json ?: @"");
        UIAlertController *a=[UIAlertController alertControllerWithTitle:applied?@"配置已导入":@"无法导入"
            message:applied?[NSString stringWithFormat:@"已应用 %lu 项 SodaGlass 配置。",(unsigned long)applied]:@"剪贴板中没有有效的 SodaGlass 配置 JSON。"
            preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
        if(applied) [self refreshAfterConfigurationChange];
    } else if(path.section==7 && path.row==2){
        for(NSString *key in @[@"SodaGlass.material",@"SodaGlass.globalRadius",@"SodaGlass.globalAlpha",
                                @"SodaGlass.radius",@"SodaGlass.alpha",@"SodaGlass.inset",@"SodaGlass.lift"])
            [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
        [self refreshAfterConfigurationChange];
    } else if(path.section==7 && path.row==3){
        UIAlertController *confirmation=[UIAlertController alertControllerWithTitle:@"恢复全部默认设置"
            message:@"将清除 SodaGlass 的全部自定义配置，汽水音乐自身设置不会受到影响。"
            preferredStyle:UIAlertControllerStyleAlert];
        [confirmation addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        __weak typeof(self) weakSelf=self;
        [confirmation addAction:[UIAlertAction actionWithTitle:@"恢复默认" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
            __strong typeof(weakSelf) strongSelf=weakSelf;
            if(!strongSelf) return;
            for(NSString *key in NSUserDefaults.standardUserDefaults.dictionaryRepresentation.allKeys)
                if([key hasPrefix:SGPreferencePrefix]) [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
            SGThemeReset();
            [strongSelf refreshAfterConfigurationChange];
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
