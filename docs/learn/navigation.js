// Keep the links inline on desktop and in browsers without native popovers.
const toggle = document.querySelector('.menu-toggle');
if (toggle && 'showPopover' in HTMLElement.prototype) {
  const menu = document.createElement('div');
  menu.id = toggle.getAttribute('popovertarget');
  const mobile = matchMedia('(max-width: 699px)');
  function layout() {
    if (mobile.matches) {
      menu.popover = 'auto';
      while (toggle.nextSibling) menu.append(toggle.nextSibling);
      toggle.after(menu);
      toggle.classList.add('ready');
    } else {
      toggle.classList.remove('ready');
      menu.replaceWith(...menu.childNodes);
    }
  }
  layout();
  mobile.addEventListener('change', layout);
}
