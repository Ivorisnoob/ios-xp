#import "AASettingsDomainPickerViewController.h"
#import "AALocalization.h"
#import "AASettings.h"

@interface AASettingsDomainPickerViewController ()

@property(nonatomic, strong) NSArray<NSNumber *> *presets;

@end

@implementation AASettingsDomainPickerViewController

//
// lifecycle
//
- (instancetype)init {
  return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
  [super viewDidLoad];

  self.title = AALocalizedString(@"row.replacementDomain");
  self.tableView.rowHeight = UITableViewAutomaticDimension;
  self.tableView.estimatedRowHeight = 44.0;
  self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

  self.presets = @[
    @(AASettingsTargetPresetStable), @(AASettingsTargetPresetBeta),
    @(AASettingsTargetPresetMirror), @(AASettingsTargetPresetCustom)
  ];
}

#pragma mark - table view data source

- (NSInteger)tableView:(UITableView *)tableView
    numberOfRowsInSection:(NSInteger)section {
  return (NSInteger)self.presets.count;
}

- (NSString *)tableView:(UITableView *)tableView
    titleForFooterInSection:(NSInteger)section {
  return AALocalizedString(@"footer.domainPicker");
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
  AASettingsTargetPreset preset =
      (AASettingsTargetPreset)self.presets[indexPath.row].integerValue;

  UITableViewCell *cell =
      [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                             reuseIdentifier:nil];

  cell.textLabel.text = [AASettings titleForPreset:preset];

  if (preset == AASettingsTargetPresetCustom) {
    NSString *custom = [AASettings shared].customTargetDomain;
    cell.detailTextLabel.text =
        custom.length > 0 ? custom : AALocalizedString(@"notSet");
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
  } else {
    NSString *host = [AASettings serviceHostForPreset:preset];
    cell.detailTextLabel.text = host ?: [AASettings baseDomainForPreset:preset];
  }

  cell.detailTextLabel.adjustsFontSizeToFitWidth = YES;
  cell.detailTextLabel.minimumScaleFactor = 0.8;

  if ([AASettings shared].targetPreset == preset) {
    cell.accessoryType = UITableViewCellAccessoryCheckmark;
    if (preset == AASettingsTargetPresetCustom) {
      cell.accessoryType = UITableViewCellAccessoryCheckmark;
    }
  }

  return cell;
}

#pragma mark - table view delegate

- (void)tableView:(UITableView *)tableView
    didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
  [tableView deselectRowAtIndexPath:indexPath animated:YES];

  AASettingsTargetPreset preset =
      (AASettingsTargetPreset)self.presets[indexPath.row].integerValue;

  if (preset == AASettingsTargetPresetCustom) {
    [self promptForCustomDomain];
    return;
  }

  [[AASettings shared] setTargetPreset:preset];
  [self.tableView reloadData];
}

#pragma mark - actions

- (void)promptForCustomDomain {
  NSString *current = [AASettings shared].customTargetDomain;

  UIAlertController *alert = [UIAlertController
      alertControllerWithTitle:AALocalizedString(@"alert.customDomain.title")
                       message:AALocalizedString(@"alert.customDomain.message")
                preferredStyle:UIAlertControllerStyleAlert];

  [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
    textField.text = current;
    textField.placeholder = @"example.com";
    textField.keyboardType = UIKeyboardTypeURL;
    textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    textField.autocorrectionType = UITextAutocorrectionTypeNo;
    textField.clearButtonMode = UITextFieldViewModeWhileEditing;
  }];

  __weak AASettingsDomainPickerViewController *weakSelf = self;
  [alert addAction:[UIAlertAction
                       actionWithTitle:AALocalizedString(@"button.cancel")
                                 style:UIAlertActionStyleCancel
                               handler:nil]];
  [alert
      addAction:
          [UIAlertAction
              actionWithTitle:AALocalizedString(@"button.save")
                        style:UIAlertActionStyleDefault
                      handler:^(UIAlertAction *action) {
                        AASettingsDomainPickerViewController *strongSelf =
                            weakSelf;
                        if (!strongSelf) {
                          return;
                        }

                        NSString *value = [alert.textFields.firstObject.text
                            stringByTrimmingCharactersInSet:
                                [NSCharacterSet
                                    whitespaceAndNewlineCharacterSet]];

                        if (value.length == 0) {
                          [strongSelf
                              showAlertWithTitle:AALocalizedString(
                                                     @"alert.emptyValue.title")
                                         message:
                                             AALocalizedString(
                                                 @"alert.emptyValue.message")];
                          return;
                        }

                        [[AASettings shared] setCustomTargetDomain:value];
                        [[AASettings shared]
                            setTargetPreset:AASettingsTargetPresetCustom];
                        [strongSelf.tableView reloadData];
                      }]];

  [self presentViewController:alert animated:YES completion:nil];
}

- (void)showAlertWithTitle:(NSString *)title message:(NSString *)message {
  UIAlertController *alert =
      [UIAlertController alertControllerWithTitle:title
                                          message:message
                                   preferredStyle:UIAlertControllerStyleAlert];
  [alert
      addAction:[UIAlertAction actionWithTitle:AALocalizedString(@"button.ok")
                                         style:UIAlertActionStyleDefault
                                       handler:nil]];
  [self presentViewController:alert animated:YES completion:nil];
}

@end
