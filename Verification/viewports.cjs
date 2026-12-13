// Shared across the original TSX capture, raw comparison and offline viewer.
const profiles = [
  {id:"mac", platform:"macOS", flag:null, folder:"", width:680, height:600, scale:2},
  {id:"ios", platform:"iOS", flag:"--phone", folder:"phone", width:402, height:874, scale:2},
  {id:"ios3", platform:"iOS", flag:"--phone-3x", folder:"phone3", width:402, height:874, scale:3},
  {id:"ipad", platform:"iPadOS", flag:"--ipad", folder:"ipad", width:820, height:1180, scale:2}
];
function variant(profile, dark) {
  const theme = dark ? "Dark" : "Light";
  const suffix = (profile.folder ? "-"+profile.folder : "") + (dark ? "-dark" : "");
  return {...profile, dark, theme, suffix, key:profile.id+"-"+theme.toLowerCase(),
    native:suffix ? suffix.slice(1) : "native"};
}
function selected() {
  const match=profiles.filter(p=>p.flag && process.argv.includes(p.flag));
  if(match.length>1) throw Error("Select one viewport at a time");
  return variant(match[0]||profiles[0], process.argv.includes("--dark"));
}
module.exports={profiles, variant, selected};
