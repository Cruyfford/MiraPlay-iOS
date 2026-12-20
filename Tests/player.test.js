const vm = require("node:vm");
const assert = require("node:assert/strict");
const js = require("node:fs").readFileSync(__dirname+"/../player.js","utf8");
function probe(currentSrc) {
  return vm.runInNewContext(js, {
    URL, location:new URL("https://kawaiianime.cc/watch/206814?num=11"),
    document:{querySelectorAll:()=>[{currentSrc,clientWidth:800,clientHeight:450,videoHeight:1080}],
      querySelector:()=>({textContent:"Test"})}
  });
}
const src="https://video.kawaii-anime.com/video/example?v=1";
assert.equal(probe(src).link,src);
assert.equal(probe(src).height,1080);
for(const s of ["blob:test","https://example.org/file",src.split("?")[0]+".m3u8"]) assert.equal(probe(s),null);
