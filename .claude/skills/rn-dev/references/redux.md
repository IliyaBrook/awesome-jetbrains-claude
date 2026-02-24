# Redux & RTK Query Patterns

## Table of Contents
- [Store Structure](#store-structure)
- [Redux Slice Template](#redux-slice-template)
- [RTK Query API Template](#rtk-query-api-template)
- [Infinite Scroll Pattern](#infinite-scroll-pattern)
- [Optimistic Updates Pattern](#optimistic-updates-pattern)
- [Registering in Store](#registering-in-store)
- [Typed Hooks](#typed-hooks)

## Store Structure

```
store/
├── index.ts          # configureStore + re-exports all
├── hooks.ts          # useAppDispatch, useAppSelector
├── api/
│   ├── baseQuery.ts  # fetchBaseQuery with JWT refresh
│   ├── authApi.ts
│   ├── packsApi.ts
│   ├── routesApi.ts
│   └── categoriesApi.ts
└── slices/
    ├── index.ts      # re-exports all slices
    ├── authSlice.ts
    ├── onboardingSlice.ts
    ├── packCreationSlice.ts
    └── packItemsSlice.ts
```

## Redux Slice Template

```tsx
import { createSlice, PayloadAction } from '@reduxjs/toolkit';

// --- Types ---
export interface FeatureItem {
  id: string;
  name: string;
  isActive: boolean;
}

export interface FeatureState {
  items: FeatureItem[];
  selectedId: string | null;
}

// --- Initial State ---
const initialState: FeatureState = {
  items: [],
  selectedId: null,
};

// --- Slice ---
const featureSlice = createSlice({
  name: 'feature',
  initialState,
  reducers: {
    setItems: (state, action: PayloadAction<FeatureItem[]>) => {
      state.items = action.payload;
    },
    selectItem: (state, action: PayloadAction<string>) => {
      state.selectedId = action.payload;
    },
    toggleItem: (state, action: PayloadAction<string>) => {
      const item = state.items.find((i) => i.id === action.payload);
      if (item) {
        item.isActive = !item.isActive;
      }
    },
    clearFeature: () => initialState,
  },
});

// --- Actions ---
export const { setItems, selectItem, toggleItem, clearFeature } =
  featureSlice.actions;

// --- Selectors ---
export const selectFeatureItems = (state: { feature: FeatureState }) =>
  state.feature.items;

export const selectSelectedItem = (state: { feature: FeatureState }) => {
  const { items, selectedId } = state.feature;
  return items.find((i) => i.id === selectedId) ?? null;
};

export default featureSlice.reducer;
```

Key conventions:
- Types exported from the slice file
- `PayloadAction<T>` for typed actions
- Selectors defined in same file, using slice state type
- `clearFeature: () => initialState` for reset pattern
- Default export for reducer, named exports for everything else

## RTK Query API Template

```tsx
import { createApi } from '@reduxjs/toolkit/query/react';
import { baseQueryWithReauth } from './baseQuery';

// --- Types ---
export interface Resource {
  _id: string;
  name: string;
  createdAt: string;
}

export interface CreateResourceInput {
  name: string;
}

// --- API ---
export const resourceApi = createApi({
  reducerPath: 'resourceApi',
  baseQuery: baseQueryWithReauth,
  tagTypes: ['Resources'],
  endpoints: (build) => ({
    // GET /resources
    getResources: build.query<Resource[], void>({
      query: () => '/resources',
      providesTags: (result) =>
        result
          ? [
              ...result.map(({ _id }) => ({ type: 'Resources' as const, id: _id })),
              { type: 'Resources', id: 'LIST' },
            ]
          : [{ type: 'Resources', id: 'LIST' }],
    }),

    // GET /resources/:id
    getResourceById: build.query<Resource, string>({
      query: (id) => `/resources/${id}`,
      providesTags: (_result, _error, id) => [{ type: 'Resources', id }],
    }),

    // POST /resources
    createResource: build.mutation<Resource, CreateResourceInput>({
      query: (body) => ({
        url: '/resources',
        method: 'POST',
        body,
      }),
      invalidatesTags: [{ type: 'Resources', id: 'LIST' }],
    }),

    // PATCH /resources/:id
    updateResource: build.mutation<Resource, { id: string; name: string }>({
      query: ({ id, ...body }) => ({
        url: `/resources/${id}`,
        method: 'PATCH',
        body,
      }),
      invalidatesTags: (_result, _error, { id }) => [
        { type: 'Resources', id },
      ],
    }),

    // DELETE /resources/:id
    deleteResource: build.mutation<void, string>({
      query: (id) => ({
        url: `/resources/${id}`,
        method: 'DELETE',
      }),
      invalidatesTags: [{ type: 'Resources', id: 'LIST' }],
    }),
  }),
});

// --- Export hooks ---
export const {
  useGetResourcesQuery,
  useGetResourceByIdQuery,
  useCreateResourceMutation,
  useUpdateResourceMutation,
  useDeleteResourceMutation,
} = resourceApi;
```

Key conventions:
- Always use `baseQueryWithReauth` (handles JWT refresh)
- Tag-based cache invalidation: `providesTags` + `invalidatesTags`
- IDs use `_id` (MongoDB format)
- Prefix unused params with `_` (e.g., `_result`, `_error`)
- Types exported from API file
- Hooks auto-exported at bottom

## Infinite Scroll Pattern

```tsx
getPaginatedItems: build.query<PaginatedResponse<Item>, GetItemsParams>({
  query: ({ limit = 20, cursor, status }) => ({
    url: '/items',
    params: {
      limit,
      ...(cursor && { cursor }),
      ...(status && { status }),
    },
  }),
  // Unique cache key per filter combination
  serializeQueryArgs: ({ endpointName, queryArgs }) => {
    return `${endpointName}-${queryArgs.status ?? 'all'}`;
  },
  // Merge pages: first page replaces, subsequent pages append
  merge: (currentCache, newItems, { arg }) => {
    if (!arg.cursor) return newItems;
    return {
      data: [...currentCache.data, ...newItems.data],
      nextCursor: newItems.nextCursor,
      hasMore: newItems.hasMore,
    };
  },
  forceRefetch: ({ currentArg, previousArg }) => {
    return currentArg?.cursor !== previousArg?.cursor;
  },
  providesTags: (result) =>
    result
      ? [
          ...result.data.map(({ _id }) => ({ type: 'Tag' as const, id: _id })),
          { type: 'Tag', id: 'LIST' },
        ]
      : [{ type: 'Tag', id: 'LIST' }],
}),
```

`PaginatedResponse<T>` type:
```tsx
export interface PaginatedResponse<T> {
  data: T[];
  nextCursor: string | null;
  hasMore: boolean;
}
```

## Optimistic Updates Pattern

```tsx
updateItem: build.mutation<Item, { id: string; name: string }>({
  query: ({ id, ...body }) => ({
    url: `/items/${id}`,
    method: 'PATCH',
    body,
  }),
  async onQueryStarted({ id, name }, { dispatch, queryFulfilled }) {
    // 1. Optimistically update cache
    const patchResult = dispatch(
      resourceApi.util.updateQueryData('getItems', undefined, (draft) => {
        const item = draft.find((i) => i._id === id);
        if (item) {
          item.name = name;
        }
      })
    );

    try {
      await queryFulfilled;
    } catch {
      // 2. Revert on error
      patchResult.undo();
    }
  },
  invalidatesTags: (_result, _error, { id }) => [
    { type: 'Resources', id },
  ],
}),
```

When updating multiple caches, create separate `patchResult` for each and undo all on error.

## Registering in Store

After creating a new API or slice, register it in `store/index.ts`:

```tsx
// 1. Import
import { resourceApi } from './api/resourceApi';
import featureReducer from './slices/featureSlice';

// 2. Add to configureStore reducer
reducer: {
  [resourceApi.reducerPath]: resourceApi.reducer,  // API
  feature: featureReducer,                          // Slice
  // ... existing reducers
},

// 3. Add middleware (API only)
middleware: (getDefaultMiddleware) =>
  getDefaultMiddleware({...}).concat(
    resourceApi.middleware,
    // ... existing middleware
  ),

// 4. Re-export
export * from './api/resourceApi';
export * from './slices/featureSlice';
```

For slices, also add to `store/slices/index.ts`:
```tsx
export * from './featureSlice';
export { default as featureReducer } from './featureSlice';
```

## Typed Hooks

Always use typed hooks from `@/store`:

```tsx
import { useAppDispatch, useAppSelector } from '@/store';

// In component:
const dispatch = useAppDispatch();
const items = useAppSelector(selectFeatureItems);

// RTK Query hooks:
const { data, isLoading, error } = useGetResourcesQuery();
const [createResource, { isLoading: isCreating }] = useCreateResourceMutation();
```
