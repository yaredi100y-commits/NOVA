'use client';

import { useEffect, useId, useMemo } from 'react';

type GoogleAdSlot = {
  addService: (service: unknown) => GoogleAdSlot;
};

type GoogleTag = {
  cmd: Array<() => void>;
  defineSlot: (
    adUnitPath: string,
    sizes: number[][],
    elementId: string,
  ) => GoogleAdSlot | null;
  pubads: () => unknown;
  enableServices: () => void;
  display: (elementId: string) => void;
  destroySlots: (slots?: GoogleAdSlot[]) => boolean;
};

declare global {
  interface Window {
    googletag?: GoogleTag;
    __novaGoogleAdServicesEnabled?: boolean;
  }
}

type GooglePublisherSlotProps = {
  /** Full Ad Manager path, e.g. /network-code/site/home-banner. */
  adUnitPath: string;
  /** Consent must come from the site's implemented CMP; never default this to true. */
  consentGranted: boolean;
  /** Responsive fixed sizes, e.g. [[300, 250], [336, 280]]. */
  sizes?: number[][];
  className?: string;
};

const GPT_SCRIPT_ID = 'nova-google-publisher-tag';

export function GooglePublisherSlot({
  adUnitPath,
  consentGranted,
  sizes = [[300, 250], [336, 280]],
  className,
}: GooglePublisherSlotProps) {
  const reactId = useId();
  const elementId = useMemo(
    () => `nova-gpt-${reactId.replace(/[^a-zA-Z0-9_-]/g, '')}`,
    [reactId],
  );

  useEffect(() => {
    if (
      process.env.NEXT_PUBLIC_GOOGLE_ADS_ENABLED !== 'true' ||
      !consentGranted ||
      !adUnitPath.startsWith('/') ||
      sizes.length === 0
    ) {
      return;
    }

    let active = true;
    window.googletag = window.googletag || { cmd: [] };

    let script = document.getElementById(GPT_SCRIPT_ID) as HTMLScriptElement | null;
    if (!script) {
      script = document.createElement('script');
      script.id = GPT_SCRIPT_ID;
      script.async = true;
      script.src = 'https://securepubads.g.doubleclick.net/tag/js/gpt.js';
      script.crossOrigin = 'anonymous';
      document.head.appendChild(script);
    }

    window.googletag.cmd.push(() => {
      if (!active || !window.googletag) return;

      const slot = window.googletag
        .defineSlot(adUnitPath, sizes, elementId)
        ?.addService(window.googletag.pubads());

      if (!slot) return;

      if (!window.__novaGoogleAdServicesEnabled) {
        window.googletag.enableServices();
        window.__novaGoogleAdServicesEnabled = true;
      }

      window.googletag.display(elementId);

      const host = document.getElementById(elementId);
      if (host) host.dataset.googleAdSlotReady = 'true';

      cleanupSlot = () => {
        window.googletag?.destroySlots([slot]);
      };
    });

    let cleanupSlot: (() => void) | undefined;
    return () => {
      active = false;
      cleanupSlot?.();
    };
  }, [adUnitPath, consentGranted, elementId, sizes]);

  if (
    process.env.NEXT_PUBLIC_GOOGLE_ADS_ENABLED !== 'true' ||
    !consentGranted
  ) {
    return null;
  }

  return (
    <div
      id={elementId}
      className={className}
      aria-label="Advertisement"
      data-ad-provider="google-ad-manager"
      style={{ minHeight: 250, width: '100%', overflow: 'hidden' }}
    />
  );
}
