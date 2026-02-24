# Custom Hooks Patterns

## Table of Contents
- [File Structure](#file-structure)
- [Hook Template](#hook-template)
- [Return Type Pattern](#return-type-pattern)
- [Options Pattern](#options-pattern)
- [Cache-Reading Hook](#cache-reading-hook)
- [Debounce + Search Hook](#debounce--search-hook)
- [Animation Hook](#animation-hook)
- [Barrel Export](#barrel-export)

## File Structure

```
hooks/
├── index.ts                    # Barrel export for ALL hooks
├── useDebounce.ts              # Simple utility hook
├── usePackItemNames.ts         # Cache-reading hook
├── useRouteSearch.ts           # Search with debounce
├── useBottomSheetAnimation.ts  # Animation hook
├── useWeightQuantityInput.ts   # Input logic hook
├── useSlideInScreen.ts         # Screen animation hook
├── useErrorModal.ts            # Error state hook
├── useSafeAreaPadding.ts       # Platform utility
├── auth/
│   ├── index.ts                # Auth hooks barrel
│   └── useAuthNavigation.ts
└── useClientOnlyValue.web.ts   # Platform-specific (.web.ts)
```

## Hook Template

```tsx
import { useState, useCallback, useMemo } from 'react';

export interface UseFeatureOptions {
  /** Initial value */
  initialValue?: string;
  /** Callback on change */
  onChange?: (value: string) => void;
}

export interface UseFeatureResult {
  value: string;
  setValue: (value: string) => void;
  reset: () => void;
  isModified: boolean;
}

export function useFeature({
  initialValue = '',
  onChange,
}: UseFeatureOptions = {}): UseFeatureResult {
  const [value, setValueState] = useState(initialValue);

  const setValue = useCallback(
    (newValue: string) => {
      setValueState(newValue);
      onChange?.(newValue);
    },
    [onChange]
  );

  const reset = useCallback(() => {
    setValueState(initialValue);
  }, [initialValue]);

  const isModified = useMemo(
    () => value !== initialValue,
    [value, initialValue]
  );

  return { value, setValue, reset, isModified };
}
```

Key rules:
- Named function export (NOT default)
- Export `Options` and `Result` interfaces
- `useCallback` for function returns, `useMemo` for computed values
- Default parameter with `= {}` or `= ''` where applicable

## Return Type Pattern

Always define and export explicit return type interfaces:

```tsx
export interface UseErrorModalResult {
  errorMessage: string | null;
  showError: (message: string) => void;
  clearError: () => void;
  isVisible: boolean;
}

export function useErrorModal(): UseErrorModalResult { ... }
```

## Options Pattern

For hooks with configuration, use an options object:

```tsx
export interface UseBottomSheetAnimationOptions {
  snapPoints: number[];
  initialSnap?: number;
  onClose?: () => void;
}

export function useBottomSheetAnimation(
  options: UseBottomSheetAnimationOptions
): UseBottomSheetAnimationResult { ... }
```

## Cache-Reading Hook

Read from RTK Query cache without triggering fetches:

```tsx
import { useMemo } from 'react';
import { useGetResourceQuery } from '@/store';

interface UseResourceNamesOptions {
  resourceId?: string;
  excludeId?: string;
}

export function useResourceNames({
  resourceId,
  excludeId,
}: UseResourceNamesOptions = {}): string[] {
  // skip: true prevents fetching — only reads from cache
  const { data } = useGetResourceQuery(resourceId ?? '', {
    skip: !resourceId,
  });

  return useMemo(() => {
    if (!data) return [];
    return data.items
      .filter((item) => !excludeId || item._id !== excludeId)
      .map((item) => item.name);
  }, [data, excludeId]);
}
```

## Debounce + Search Hook

```tsx
import { useState, useEffect } from 'react';
import { useSearchQuery } from '@/store';
import { useDebounce } from './useDebounce';

export interface UseSearchResult {
  query: string;
  setQuery: (q: string) => void;
  results: SearchItem[];
  isLoading: boolean;
}

export function useSearch(): UseSearchResult {
  const [query, setQuery] = useState('');
  const debouncedQuery = useDebounce(query, 300);

  const { data, isLoading } = useSearchQuery(debouncedQuery, {
    skip: debouncedQuery.length < 2,
  });

  return {
    query,
    setQuery,
    results: data ?? [],
    isLoading,
  };
}
```

## Animation Hook

```tsx
import { useCallback } from 'react';
import { useSharedValue, useAnimatedStyle, withTiming, ViewStyle } from 'react-native-reanimated';

export interface UseSlideInScreenResult {
  animatedStyle: ViewStyle;
  show: () => void;
  hide: () => void;
}

export function useSlideInScreen(): UseSlideInScreenResult {
  const translateX = useSharedValue(300);

  const animatedStyle = useAnimatedStyle(() => ({
    transform: [{ translateX: translateX.value }],
  }));

  const show = useCallback(() => {
    translateX.value = withTiming(0, { duration: 300 });
  }, [translateX]);

  const hide = useCallback(() => {
    translateX.value = withTiming(300, { duration: 300 });
  }, [translateX]);

  return { animatedStyle, show, hide };
}
```

## Barrel Export

Every hook MUST be exported from `hooks/index.ts`:

```tsx
export { useFeature, UseFeatureOptions, UseFeatureResult } from './useFeature';
```

Export: hook function + Options interface + Result interface.

Sub-groups use `export * from './auth'` pattern.
