
### Stack: Mobile app (Expo + React Native + TypeScript)
- Install: `npm install`
- Run: `npx expo start` (scan the QR code with Expo Go on your phone)
- Test: `npm test` (Jest + React Native Testing Library)
- Lint/typecheck: `npx expo lint` and `npx tsc --noEmit`
- Entry point is `App.tsx`. Put screens in `src/screens/`, shared components in `src/components/`, tests in `__tests__/`. If navigation is needed, propose Expo Router or React Navigation in a plan first.
- Test on both Android and iOS layouts; avoid platform-specific code unless needed.
