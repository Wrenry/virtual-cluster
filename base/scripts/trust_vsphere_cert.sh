#! /bin/bash

curl -k -o /tmp/vc-certs.zip https://$VSPHERE_SERVER/certs/download.zip
cd /tmp && unzip -o vc-certs.zip
sudo cp certs/lin/*.0 /etc/pki/ca-trust/source/anchors/vcenter-ca.crt   # use the .0 file that isn't a .r0 CRL
sudo update-ca-trust
curl -sI https://$VSPHERE_SERVER | head -1                              # works without -k now
