// Load Google's sign-in UI only when the tracker has an OAuth client configured.
let googleLibrary;
window.renderCollegeLogin = async function (host, client, domain, nonce, width, callback) {
  try {
    googleLibrary ??= new Promise((resolve, reject) => {
      const script = document.createElement('script');
      script.src = 'https://accounts.google.com/gsi/client';
      script.onload = resolve;
      script.onerror = reject;
      document.head.appendChild(script);
    });
    await googleLibrary;
    google.accounts.id.initialize({
      client_id: client, nonce, hd: domain, auto_select: false,
      callback: result => callback(result.credential || '')
    });
    google.accounts.id.renderButton(host, {
      type: 'standard', theme: 'filled_black', size: 'large',
      text: 'continue_with', shape: 'rectangular', width
    });
  } catch {
    callback('');
  }
};
