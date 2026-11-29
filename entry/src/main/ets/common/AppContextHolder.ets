import { common } from '@kit.AbilityKit';

export class AppContextHolder {
  private static abilityContext: common.UIAbilityContext | null = null;

  static setContext(context: common.UIAbilityContext): void {
    AppContextHolder.abilityContext = context;
  }

  static getContext(): common.UIAbilityContext | null {
    return AppContextHolder.abilityContext;
  }
}
