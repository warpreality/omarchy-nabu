from pathlib import Path
import re
s=Path('stock.dts').read_text()
labels={'soc':'soc@0','gcc':'clock-controller@100000','config_noc':'interconnect@1500000','mc_virt':'interconnect@163a000','mmss_noc':'interconnect@1740000','gem_noc':'interconnect@9680000','videocc':'clock-controller@ab00000','apps_smmu':'iommu@15000000','rpmhpd':'power-controller','venus_mem':'memory@97600000'}
for name,i in zip('min_svs low_svs svs svs_l1 nom turbo'.split(),[2,3,4,5,7,10]):labels['rpmhpd_opp_'+name]='opp'+str(i)
for k,v in labels.items():
 s,n=re.subn(r'(?m)^(\s*)'+v+r' \{',r'\1'+k+': '+v+' {',s)
 assert n==1,(k,n)
Path('test.dts').write_text(s+Path('iris.pp').read_text().replace('sm8150/xiaomi/','sm8150/Xiaomi/'))
