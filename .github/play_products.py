#!/usr/bin/env python3
"""Inspect/create/activate Play products pro_weekly/monthly/yearly/lifetime.
Prices US base weekly 6.99 monthly 14.99 yearly 59.99 lifetime 99.99;
regional prices via pricing:convertRegionPrices. Modes: inspect|apply.
Never submits for review (product APIs are separate from edits)."""
import json,sys
from google.oauth2 import service_account
from google.auth.transport.requests import AuthorizedSession
pkg=sys.argv[1] if len(sys.argv)>1 else 'com.roidnet.pmpprep'
mode=sys.argv[2] if len(sys.argv)>2 else 'inspect'
c=service_account.Credentials.from_service_account_file('play-sa.json',scopes=['https://www.googleapis.com/auth/androidpublisher'])
s=AuthorizedSession(c)
def _hard_stop_429(r,*a,**k):
    if r.status_code==429:
        print('429 RATE LIMIT - HARD STOP',r.request.method,r.url); sys.exit(3)
s.hooks['response'].append(_hard_stop_429)
B=f'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{pkg}'
# Discount offer (welcome): yearly 59.99->44.99, lifetime 99.99->74.99.
# Prices: docs/store/competitor-study.md (2026-12-17), verified vs code.
TARGETS={'pro_weekly':6.99,'pro_monthly':14.99,'pro_yearly':59.99,'pro_lifetime':99.99,'pro_yearly_discount':44.99,'pro_lifetime_discount':74.99}
PERIODS={'pro_weekly':'P1W','pro_monthly':'P1M','pro_yearly':'P1Y','pro_yearly_discount':'P1Y'}
TITLES={'pro_weekly':('Pro Weekly','Unlock all questions for a week'),'pro_monthly':('Pro Monthly','Unlock all questions for a month'),'pro_yearly':('Pro Yearly','Unlock all questions for a year'),'pro_lifetime':('Pro Lifetime','Unlock all questions forever'),'pro_yearly_discount':('Pro Yearly Offer','Unlock all questions for a year'),'pro_lifetime_discount':('Pro Lifetime Offer','Unlock all questions forever')}
# Localized product listings (en-US/ar/es-ES) for every product.
LOC_TITLES={
 'pro_weekly':{'en-US':('Pro Weekly','Unlock all questions for a week'),'ar':('Pro أسبوعي','افتح كل الأسئلة لمدة أسبوع'),'es-ES':('Pro Semanal','Desbloquea todo por una semana')},
 'pro_monthly':{'en-US':('Pro Monthly','Unlock all questions for a month'),'ar':('Pro شهري','افتح كل الأسئلة لمدة شهر'),'es-ES':('Pro Mensual','Desbloquea todo por un mes')},
 'pro_yearly':{'en-US':('Pro Yearly','Unlock all questions for a year'),'ar':('Pro سنوي','افتح كل الأسئلة لمدة سنة'),'es-ES':('Pro Anual','Desbloquea todo por un año')},
 'pro_lifetime':{'en-US':('Pro Lifetime','Unlock all questions forever'),'ar':('Pro مدى الحياة','افتح كل الأسئلة للأبد'),'es-ES':('Pro De por vida','Desbloquea todo para siempre')},
 'pro_yearly_discount':{'en-US':('Pro Yearly Offer','Unlock all questions for a year'),'ar':('Pro سنوي - عرض','افتح كل الأسئلة لمدة سنة'),'es-ES':('Pro Anual Oferta','Desbloquea todo por un año')},
 'pro_lifetime_discount':{'en-US':('Pro Lifetime Offer','Unlock all questions forever'),'ar':('Pro مدى الحياة - عرض','افتح كل الأسئلة للأبد'),'es-ES':('Pro De por vida Oferta','Desbloquea todo para siempre')},
}
def listings(suf,benefits=False):
    out=[]
    for lang,(title,desc) in LOC_TITLES[suf].items():
        item={'languageCode':lang,'title':title,'description':desc}
        if benefits: item['benefits']=['Unlock all questions']
        out.append(item)
    return out
def money(v,cur='USD'):
    u=int(v); n=int(round((v-u)*1e9)); q={'currencyCode':cur,'units':str(u)}
    if n: q['nanos']=n
    return q
def val(p): return int(p.get('units','0'))+p.get('nanos',0)/1e9 if p else None
def convert(usd):
    r=s.post(B+'/pricing:convertRegionPrices',json={'price':money(usd)})
    print('CONVERT',usd,r.status_code, r.text[:500] if not r.ok else '')
    if not r.ok: return {},None
    d=r.json(); return d.get('convertedRegionPrices',{}),d.get('convertedOtherRegionsPrice',{})
def inspect():
    r=s.get(B+'/subscriptions'); print('SUBS',r.status_code)
    subs={x['productId']:x for x in (r.json().get('subscriptions',[]) if r.text.strip() else [])} if r.ok else {}
    for pid,x in subs.items():
        for bp in x.get('basePlans',[]):
            rc={c2['regionCode']:val(c2.get('price')) for c2 in bp.get('regionalConfigs',[]) if c2['regionCode']=='US'}
            print('SUB',pid,bp['basePlanId'],bp.get('state'),'US=',rc.get('US'),'regions=',len(bp.get('regionalConfigs',[])))
    r=s.get(B+'/oneTimeProducts'); print('OTPS',r.status_code)
    otps={x['productId']:x for x in (r.json().get('oneTimeProducts',[]) if r.text.strip() else [])} if r.ok else {}
    for pid,x in otps.items():
        for po in x.get('purchaseOptions',[]):
            rc={c2['regionCode']:val(c2.get('price')) for c2 in po.get('regionalPricingAndAvailabilityConfigs',[]) if c2['regionCode']=='US'}
            print('OTP',pid,po.get('purchaseOptionId'),po.get('state'),'US=',rc.get('US'),'regions=',len(po.get('regionalPricingAndAvailabilityConfigs',[])))
    return subs,otps
subs,otps=inspect()
if mode!='apply': sys.exit(0)
ok=True
for suf in ('pro_weekly','pro_monthly','pro_yearly','pro_yearly_discount'):
    pid=suf if suf=='pro_yearly_discount' else f'{pkg}.{suf}'  # qualified discount id too long for Play
    if pid in subs:
        print(suf,'exists')
        r=s.patch(f'{B}/subscriptions/{pid}',params={'updateMask':'listings','regionsVersion.version':'2026/01'},json={'productId':pid,'listings':listings(suf,benefits=True)})
        print(' PATCH_LISTINGS',suf,r.status_code,r.text[:400] if not r.ok else ''); ok=ok and r.ok
        for bp in subs[pid].get('basePlans',[]):
            if bp.get('state')!='ACTIVE':
                r=s.post(f"{B}/subscriptions/{pid}/basePlans/{bp['basePlanId']}:activate",json={})
                print(' ACTIVATE',bp['basePlanId'],r.status_code,r.text[:500]); ok=ok and r.ok
        continue
    conv,other=convert(TARGETS[suf])
    regional=[{'regionCode':rc,'newSubscriberAvailability':True,'price':(price.get('price') if isinstance(price,dict) and 'price' in price else price)} for rc,price in conv.items()]
    if not any(x['regionCode']=='US' for x in regional):
        regional.append({'regionCode':'US','newSubscriberAvailability':True,'price':money(TARGETS[suf])})
    title,desc=TITLES[suf]
    body={'productId':pid,'listings':listings(suf,benefits=True),'basePlans':[{'basePlanId':suf.replace('pro_','').replace('_','-'),'autoRenewingBasePlanType':{'billingPeriodDuration':PERIODS[suf],'gracePeriodDuration':'P3D','resubscribeState':'RESUBSCRIBE_STATE_ACTIVE'},'regionalConfigs':regional,'otherRegionsConfig':{'usdPrice':(other or {}).get('usdPrice',money(TARGETS[suf])),'eurPrice':(other or {}).get('eurPrice',money(round(TARGETS[suf]*0.92,2),'EUR')),'newSubscriberAvailability':True}}]}
    r=s.post(B+'/subscriptions',params={'productId':pid,'regionsVersion.version':'2026/01'},json=body)
    print('CREATE_SUB',pid,r.status_code,r.text[:1000]); ok=ok and r.ok
    if r.ok:
        bp_id=suf.replace('pro_','').replace('_','-')
        r=s.post(f'{B}/subscriptions/{pid}/basePlans/{bp_id}:activate',json={})
        print(' ACTIVATE',bp_id,r.status_code,r.text[:500]); ok=ok and r.ok
for suf in ('pro_lifetime','pro_lifetime_discount'):
    pid=f'{pkg}.{suf}'
    if pid in otps:
        print(suf,'exists')
        r=s.post(B+'/oneTimeProducts:batchUpdate',json={'requests':[{'oneTimeProduct':{'packageName':pkg,'productId':pid,'listings':listings(suf)},'updateMask':'listings','regionsVersion':{'version':'2026/01'},'latencyTolerance':'PRODUCT_UPDATE_LATENCY_TOLERANCE_LATENCY_TOLERANT'}]})
        print(' PATCH_LISTINGS',suf,r.status_code,r.text[:400] if not r.ok else ''); ok=ok and r.ok
        for po in otps[pid].get('purchaseOptions',[]):
            if po.get('state')!='ACTIVE':
                r=s.post(f"{B}/oneTimeProducts/{pid}/purchaseOptions:batchUpdateStates",json={'requests':[{'activatePurchaseOptionRequest':{'packageName':pkg,'productId':pid,'purchaseOptionId':po['purchaseOptionId']}}]})
                print(' ACTIVATE_OTP batchUpdateStates',po['purchaseOptionId'],r.status_code,r.text[:800]); ok=ok and r.ok
    else:
        conv,other=convert(TARGETS[suf])
        regional=[{'regionCode':rc,'price':(price.get('price') if isinstance(price,dict) and 'price' in price else price),'availability':'AVAILABLE'} for rc,price in conv.items()]
        if not any(x['regionCode']=='US' for x in regional):
            regional.append({'regionCode':'US','price':money(TARGETS[suf]),'availability':'AVAILABLE'})
        body={'packageName':pkg,'productId':pid,'listings':listings(suf),'purchaseOptions':[{'purchaseOptionId':'buy','buyOption':{'legacyCompatible':True},'regionalPricingAndAvailabilityConfigs':regional,'newRegionsConfig':{'usdPrice':(other or {}).get('usdPrice',money(TARGETS[suf])),'eurPrice':(other or {}).get('eurPrice',money(round(TARGETS[suf]*0.92,2),'EUR')),'availability':'AVAILABLE'}}]}
        r=s.post(B+'/oneTimeProducts:batchUpdate',json={'requests':[{'oneTimeProduct':body,'updateMask':'listings,purchaseOptions','regionsVersion':{'version':'2026/01'},'allowMissing':True,'latencyTolerance':'PRODUCT_UPDATE_LATENCY_TOLERANCE_LATENCY_TOLERANT'}]})
        print('CREATE_OTP',pid,r.status_code,r.text[:1000]); ok=ok and r.ok
        if r.ok:
            r=s.post(f"{B}/oneTimeProducts/{pid}/purchaseOptions:batchUpdateStates",json={'requests':[{'activatePurchaseOptionRequest':{'packageName':pkg,'productId':pid,'purchaseOptionId':'buy'}}]})
            print(' ACTIVATE_OTP buy batchUpdateStates',r.status_code,r.text[:800]); ok=ok and r.ok

# --- Price correction for products that already exist (US base exact,
# other regions scaled by USD ratio, snapped to local price points) ---
ZERO_DECIMAL=('JPY','KRW','VND','IDR','CLP','COP','HUF','TWD','XOF','XAF','ISK','UGX','PYG','KHR','LAK','MMK')
def money2(cur,v):
    u=int(v); n=int(round((v-u)*1e9))
    if n>=1000000000: u,n=u+1,n-1000000000
    q={'currencyCode':cur,'units':str(u)}
    if n: q['nanos']=n
    return q
def snap(p2,f):
    if f==1.0: return p2
    cur=p2['currencyCode']; v=val(p2)*f
    if cur in ZERO_DECIMAL:
        v=round(v/100)*100 if v>=10000 else round(v/10)*10 if v>=1000 else round(v)
    elif v>=10: v=round(v)-0.01
    else: v=round(v,2)
    return money2(cur,max(v,0.01))
def pid_of(suf): return suf if suf=='pro_yearly_discount' else f'{pkg}.{suf}'
def fix_prices():
    ok2=True
    for suf in ('pro_weekly','pro_monthly','pro_yearly','pro_yearly_discount'):
        pid=pid_of(suf); r=s.get(f'{B}/subscriptions/{pid}')
        print('PRICE_READ',suf,r.status_code)
        if not r.ok: ok2=False; continue
        x=r.json(); rv=(x.get('regionsVersion') or {}).get('version','2026/01')
        changed=False
        for bp in x.get('basePlans',[]):
            rc={c2['regionCode']:c2 for c2 in bp.get('regionalConfigs',[])}
            old=val(rc['US']['price']) if 'US' in rc else None
            if old is None or abs(old-TARGETS[suf])<0.005:
                print(' PRICE_OK',suf,'US=',old); continue
            f=TARGETS[suf]/old
            for code,cfg in rc.items():
                cfg['price']=money2('USD',TARGETS[suf]) if code=='US' else snap(cfg['price'],f)
            o=bp.get('otherRegionsConfig') or {}
            if o.get('usdPrice'): o['usdPrice']=money2('USD',TARGETS[suf])
            if o.get('eurPrice'): o['eurPrice']=snap(o['eurPrice'],f)
            bp.pop('state',None); changed=True
        if changed:
            r=s.patch(f'{B}/subscriptions/{pid}',params={'updateMask':'basePlans','regionsVersion.version':rv},json=x)
            print(' PRICE_PATCH',suf,r.status_code,r.text[:600] if not r.ok else ''); ok2=ok2 and r.ok
    for suf in ('pro_lifetime','pro_lifetime_discount'):
        pid=pid_of(suf); r=s.get(f'{B}/oneTimeProducts/{pid}')
        print('PRICE_READ',suf,r.status_code)
        if not r.ok: ok2=False; continue
        x=r.json(); rv=(x.get('regionsVersion') or {}).get('version','2026/01')
        changed=False
        for po in x.get('purchaseOptions',[]):
            rc={c2['regionCode']:c2 for c2 in po.get('regionalPricingAndAvailabilityConfigs',[])}
            old=val(rc['US']['price']) if 'US' in rc else None
            if old is None or abs(old-TARGETS[suf])<0.005:
                print(' PRICE_OK',suf,'US=',old); continue
            f=TARGETS[suf]/old
            for code,cfg in rc.items():
                cfg['price']=money2('USD',TARGETS[suf]) if code=='US' else snap(cfg['price'],f)
            n=po.get('newRegionsConfig') or {}
            if n.get('usdPrice'): n['usdPrice']=money2('USD',TARGETS[suf])
            if n.get('eurPrice'): n['eurPrice']=snap(n['eurPrice'],f)
            po.pop('state',None); changed=True
        if changed:
            r=s.post(B+'/oneTimeProducts:batchUpdate',json={'requests':[{'oneTimeProduct':x,'updateMask':'purchaseOptions','regionsVersion':{'version':rv},'latencyTolerance':'PRODUCT_UPDATE_LATENCY_TOLERANCE_LATENCY_TOLERANT'}]})
            print(' PRICE_PATCH',suf,r.status_code,r.text[:600] if not r.ok else ''); ok2=ok2 and r.ok
    return ok2
ok=fix_prices() and ok
print('--- AFTER ---'); inspect()
sys.exit(0 if ok else 1)

