// Load the original PNG attachments exported by xcresulttool, without resizing.
const fs = require('node:fs');
const path = require('node:path');
const folder=path.resolve(process.argv[2]);
const manifest=JSON.parse(fs.readFileSync(path.join(folder,"manifest.json")));
let imported=0;
for (const test of manifest) for (const file of test.attachments) {
  const raw=file.suggestedHumanReadableName.split("_")[0];
  const high=raw.startsWith("3x-"), ipad=raw.startsWith("ipad-");
  const label=ipad?raw.slice(5):high?raw.slice(3):raw;
  if (!/^(light|dark)-[a-z0-9-]+$/.test(label)) continue;
  const destination=path.join(__dirname,"Output",(ipad?"ipad":high?"phone3":"phone")+(label.startsWith("light-")?"":"-dark"));
  const name=label.slice(label.indexOf("-")+1);
  fs.mkdirSync(destination,{recursive:true});
  fs.copyFileSync(path.join(folder,path.basename(file.exportedFileName)),path.join(destination,name+".png"));
  ++imported;
}
if (!imported) throw Error("No gallery frames in test result");
console.log(imported+" mobile frames loaded.");

