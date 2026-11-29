/**
 * Doomsday Watch — Static Download Portal
 * Lightweight Vanilla JavaScript
 */

document.addEventListener('DOMContentLoaded', () => {
  console.log('DEBUG: innerWidth=' + window.innerWidth + ', docScrollW=' + document.documentElement.scrollWidth + ', bodyScrollW=' + document.body.scrollWidth);
  const bad = [];
  document.querySelectorAll('*').forEach(el => {
    if (el.scrollWidth > window.innerWidth) {
      bad.push(el.className || el.tagName);
    }
  });
  console.log('DEBUG: overflowing elements: ' + bad.join(', '));
  
  const apkBtn = document.getElementById('btn-download-apk');
  const pdfBtn = document.getElementById('btn-download-pdf');

  function attachDownloadFeedback(btn, originalLabel) {
    if (!btn) return;
    btn.addEventListener('click', () => {
      const textSpan = btn.querySelector('span');
      if (textSpan) {
        const prevText = textSpan.textContent;
        textSpan.textContent = 'Downloading...';
        setTimeout(() => {
          textSpan.textContent = prevText;
        }, 3000);
      }
    });
  }

  attachDownloadFeedback(apkBtn, 'Download APK');
  attachDownloadFeedback(pdfBtn, 'Download PDF');
});
