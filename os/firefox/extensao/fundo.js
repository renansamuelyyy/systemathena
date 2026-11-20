// Athena no Firefox: tema escuro da Athena + botão que abre/fecha o painel ao lado.
const TEMA = { colors: {
  frame: '#04090d', frame_inactive: '#04090d', tab_background_text: '#9fb6c1', tab_selected: '#0b1d26', tab_text: '#e3f3fa',
  tab_line: '#4fd8ff', tab_loading: '#4fd8ff', toolbar: '#08131a', toolbar_text: '#e3f3fa', toolbar_bottom_separator: '#0e2530',
  toolbar_field: '#04090d', toolbar_field_text: '#e3f3fa', toolbar_field_border: '#164150', toolbar_field_focus: '#04090d',
  toolbar_field_text_focus: '#e3f3fa', toolbar_field_border_focus: '#4fd8ff', toolbar_field_highlight: '#4fd8ff', toolbar_field_highlight_text: '#04121a',
  popup: '#08131a', popup_text: '#e3f3fa', popup_border: '#164150', popup_highlight: '#0f2a36', popup_highlight_text: '#ffffff',
  sidebar: '#070d12', sidebar_text: '#e3f3fa', sidebar_border: '#122630', sidebar_highlight: '#4fd8ff', sidebar_highlight_text: '#04121a',
  icons: '#9fd8ea', icons_attention: '#4fd8ff', button_background_hover: 'rgba(79,216,255,0.12)', button_background_active: 'rgba(79,216,255,0.22)',
  ntp_background: '#04070b', ntp_text: '#e3f3fa', ntp_card_background: '#08131a'
} };
browser.theme.update(TEMA).catch(() => {});
browser.runtime.onStartup.addListener(() => browser.theme.update(TEMA).catch(() => {}));
browser.browserAction.onClicked.addListener(() => browser.sidebarAction.toggle());
