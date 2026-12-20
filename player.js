(() => {
  if (!['kawaiianime.cc','www.kawaiianime.cc'].includes(location.hostname) || !location.pathname.startsWith('/watch/')) return null;
  const clip = Array.from(document.querySelectorAll('video')).filter(v=>v.currentSrc && v.clientWidth && v.clientHeight && !v.mediaKeys).sort((a,b)=>b.clientWidth*b.clientHeight-a.clientWidth*a.clientHeight)[0];
  if(!clip) return null;
  const src = new URL(clip.currentSrc);
  if(src.protocol!=='https:' || src.username || src.password || !['video.kawaii-anime.com','kawaiianime.cc','www.kawaiianime.cc'].includes(src.hostname) || /\.(m3u8?|mpd)$/i.test(src.pathname)) return null;
  const num = new URL(location.href).searchParams.get('num');
  const name = document.querySelector('main h2')?.textContent.trim() || location.pathname.split('/').pop();
  return {link:src.href,title:name+(num?' • الحلقة '+num:''),height:clip.videoHeight};
})()
