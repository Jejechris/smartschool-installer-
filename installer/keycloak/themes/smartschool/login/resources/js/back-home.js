(function () {
  function getHomeUrl() {
    var params = new URLSearchParams(window.location.search);
    var redirectUri = params.get("redirect_uri");
    if (redirectUri) {
      try {
        var parsed = new URL(redirectUri);
        return parsed.origin + "/";
      } catch (error) {
        return "/";
      }
    }
    return "/";
  }

  function mountBackHome() {
    if (document.querySelector(".smartschool-back-home")) return;
    var page = document.querySelector(".login-pf-page");
    if (!page) return;

    var link = document.createElement("a");
    link.className = "smartschool-back-home";
    link.href = getHomeUrl();
    link.setAttribute("aria-label", "Kembali ke halaman utama");
    link.innerHTML = "<span aria-hidden=\"true\">←</span> Back to Home";
    page.insertBefore(link, page.firstChild);
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", mountBackHome);
  } else {
    mountBackHome();
  }
})();
