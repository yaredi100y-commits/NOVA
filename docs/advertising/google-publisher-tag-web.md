# WINNA Web Google Publisher Tag component

The reusable `GooglePublisherSlot` component is located at
`apps/web/src/components/ads/google-publisher-slot.tsx`.

## Safety gates

- It renders nothing unless `NEXT_PUBLIC_GOOGLE_ADS_ENABLED=true`.
- It does not load Google's GPT script or request an ad unless its caller passes
  `consentGranted={true}`.
- `consentGranted` must be driven by a real, implemented consent-management
  platform (CMP). Do not hardcode it to true or treat a missing consent choice as
  consent.
- The component uses Google's official GPT script URL, queues calls through
  `googletag.cmd`, registers the slot after the element is mounted, and destroys
  its slot on unmount.
- The component is not mounted on the home page yet. No web ads are live.

## Example (only after CMP integration)

```tsx
<GooglePublisherSlot
  adUnitPath="/YOUR_NETWORK_CODE/WINNA/home-banner"
  consentGranted={cmpState.googleAdsAllowed}
  sizes={[[300, 250], [336, 280]]}
/>
```

Replace the example path with the exact Ad Manager ad unit path from the
publisher account. The network code and ad unit path are identifiers, not secrets.

## Remaining work

1. Integrate a Google-certified or otherwise policy-compliant CMP and wire its
   verified state to `consentGranted`.
2. Add responsive slot sizing and placements to approved product surfaces only.
3. Add a non-personalized/limited-ads policy path where required.
4. Test with Google test inventory and registered test devices before production.
5. Enable the feature flag only after the publisher account, site/app review,
   privacy disclosures, and ad serving have been verified.

Official GPT documentation:
https://developers.google.com/publisher-tag/guides/learn-basics
https://developers.google.com/publisher-tag/guides/control-ad-loading
