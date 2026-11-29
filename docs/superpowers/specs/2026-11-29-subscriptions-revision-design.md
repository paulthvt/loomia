# Subscriptions (#105): revision before the first testers

Revises epic #105 (written 2026-09-30). Everything in the epic still holds unless
changed here.

## Why

Paul's wife's team (10 to 20 people) starts testing next week. The gating
should be in place before strangers can sign up, but there is no rush to sell:
Paul has no company yet (micro-entrepreneur status not created). Goal: build
everything that doesn't need a company now, so selling is only store setup once
the SIRET arrives.

## Decisions

1. **Founding testers: Personal free for life.** Anyone with an account before
   the public launch. Granted by hand from the RevenueCat dashboard, lifetime
   promotional `personal` entitlement (same mechanism as #108's complimentary
   access). 10 to 20 people, so no script. Team, when it opens, is paid for
   them too. Told in the testing invite: "You're a founding tester: Loomia
   stays free for you, for life (Personal plan)."
2. **Pricing unchanged:** €4.99/month, €49.90/year, 30-day trial without a card.
3. **Order (approach A): RevenueCat now, stores later.** RevenueCat is free under
   $2.5k monthly revenue and needs no company; promotional entitlements need no
   store product.
   - Now: RevenueCat project and entitlements (the RevenueCat part of #106),
     read the entitlement (#107), grant testers and complimentary access
     (#108), export (#109), read-only (#110), trial Edge Function (#108).
   - After the SIRET: Google Play merchant profile and products, Paddle seller
     account, App Store paid agreement and products (#106, #115), paywall
     (#111), legal pages (#114), end-of-trial summary (#112), account deletion
     with a subscription (#113).
4. **Company is not a code blocker.** It is needed for: Play/App Store payment
   profiles, the EU DSA trader declaration (shows the seller's address
   publicly), Paddle seller verification, and declaring revenue. Paul starts
   the micro-entrepreneur registration in parallel.

## Approaches considered

- **A. RevenueCat now, stores later** (picked): nothing thrown away, testers
  granted through the final mechanism.
- B. Temporary "paid" flag in Supabase, RevenueCat later: contradicts the
  epic's decision 3 (RevenueCat is the source of truth for access) and means
  migrating twice.
- C. Wait for the company: wastes the lead time; export and read-only don't
  depend on any store.

## Stale parts of the epic

- "iOS purchases: blocked on the Apple Developer membership": no longer true,
  TestFlight is live (#400). #115 waits only on the company.
- Legal pages (#114) can live on the marketing site (#121, done).
- Team tier still waits on #67: workflow sharing isn't built.

## Open, for the builder of #107

- **Web before Paddle.** The Flutter SDK on web needs a billing-engine web
  config for its public key (RevenueCat Billing with a Stripe sandbox, Stripe,
  or Paddle). Check early whether a sandbox web config returns the testers'
  promotional entitlements. If not, web treats everyone as entitled until
  Paddle is connected; harmless while only testers have accounts. Builder's
  call.
- Testers must not see the trial or read-only before their grant exists:
  grant them before shipping #110.
