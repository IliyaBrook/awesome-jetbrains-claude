# Component Patterns

## Table of Contents
- [File Structure](#file-structure)
- [Component Template](#component-template)
- [Barrel Export Pattern](#barrel-export-pattern)
- [Variant Pattern](#variant-pattern)
- [Reanimated Animations](#reanimated-animations)
- [Styling](#styling)
- [Feature Component Groups](#feature-component-groups)

## File Structure

```
components/
├── index.ts                    # Barrel export for ALL components
├── AppButton.tsx               # Standalone component (simple)
├── Input.tsx                   # Standalone component
├── BottomSheet/
│   └── index.tsx               # Complex component in folder
├── packCategories/             # Feature group
│   ├── index.ts                # Re-exports all from group
│   ├── PackCategoryHeader.tsx
│   └── PackCategoryItem.tsx
└── ui/                         # Gluestack wrappers
    ├── box/index.tsx
    └── text/index.tsx
```

## Component Template

```tsx
import React from 'react';
import { Pressable, StyleSheet, Text, View, ViewStyle, StyleProp } from 'react-native';

import { Colors, FontStyles } from '@/styles';

export interface MyComponentProps {
  /** Brief description */
  title: string;
  /** Optional variant */
  variant?: 'primary' | 'secondary';
  /** Optional style override */
  style?: StyleProp<ViewStyle>;
  onPress?: () => void;
}

export function MyComponent({
  title,
  variant = 'primary',
  style,
  onPress,
}: MyComponentProps) {
  return (
    <Pressable onPress={onPress} style={[styles.container, style]}>
      <Text style={[styles.text, variant === 'secondary' && styles.textSecondary]}>
        {title}
      </Text>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  container: {
    padding: 16,
    borderRadius: 12,
    backgroundColor: Colors.baseWhite,
  },
  text: {
    ...FontStyles.bodySmBold,
    color: Colors.textMain,
  },
  textSecondary: {
    color: Colors.textSecondary,
  },
});
```

Key rules:
- Named function export (NOT default)
- Props interface exported alongside component
- `StyleSheet.create()` at bottom of file
- Import colors/fonts from `@/styles`
- Props extend RN types where applicable (e.g., `Omit<PressableProps, 'children'>`)

## Barrel Export Pattern

Every component MUST be exported from `components/index.ts`:

```tsx
// components/index.ts
export { MyComponent, MyComponentProps } from './MyComponent';
export { FeatureCard, FeatureCardProps, CardVariant } from './FeatureCard';
```

Export the component + its Props interface + any related types (variants, enums).

Feature groups have their own index.ts:
```tsx
// components/packCategories/index.ts
export { PackCategoryHeader, PackCategoryHeaderProps } from './PackCategoryHeader';
export { PackCategoryItem, PackCategoryItemProps } from './PackCategoryItem';
```

Then re-exported from main index.ts:
```tsx
export { PackCategoryHeader, PackCategoryHeaderProps, ... } from './packCategories';
```

## Variant Pattern

Use `Record<VariantName, VariantStyles>` for multi-variant components:

```tsx
export type ButtonVariant = 'green' | 'white' | 'social';

interface VariantStyles {
  background: string;
  text: string;
  fontStyle: TextStyle;
}

const VARIANT_STYLES: Record<ButtonVariant, VariantStyles> = {
  green: {
    background: Colors.brandMain,
    text: Colors.textInverse,
    fontStyle: FontStyles.bodySmBold,
  },
  white: {
    background: Colors.baseWhite,
    text: Colors.brandMain,
    fontStyle: FontStyles.bodySmBold,
  },
};
```

## Reanimated Animations

Use `react-native-reanimated` for animations:

```tsx
import Animated, {
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';

const opacity = useSharedValue(0);

useEffect(() => {
  opacity.value = withTiming(visible ? 1 : 0, { duration: 200 });
}, [visible]);

const animatedStyle = useAnimatedStyle(() => ({
  opacity: opacity.value,
}));

return <Animated.View style={[styles.container, animatedStyle]} />;
```

## Styling

Primary: `StyleSheet.create()` with `Colors` and `FontStyles` from `@/styles`.

Color usage:
- Brand: `Colors.brandMain`, `Colors.brandSecondary1/2/3`
- Text: `Colors.textMain`, `Colors.textSecondary`, `Colors.textWeak`, `Colors.textInverse`
- Categories: `Colors.categories.clothes.main`, etc. or `ColorsCategories[slug]`
- Status: `Colors.danger`, `Colors.warning`, `Colors.success`
- Borders: `Colors.border1`
- Backgrounds: `Colors.baseWhite`, `Colors.gray100`

Font usage: `FontStyles.bodySmBold`, `FontStyles.bodyXsRegular`, etc.

## Feature Component Groups

When creating components for a feature:

1. Create directory: `components/featureName/`
2. Create `index.ts` with barrel exports
3. Each component in its own file
4. Add re-export to `components/index.ts`
