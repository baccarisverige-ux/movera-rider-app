/// The design's own drawings, one colour each.
enum HomeGlyph {
  house(
    '<path fill="#000" fill-rule="evenodd" d="M10.05 2.75a3 3 0 013.9 0l6 5.15a3 3 0 011.05 2.28v7.82a3.2 3.2 0 01-3.2 3.2H15.2v-5.4a1.6 1.6 0 00-1.6-1.6h-3.2a1.6 1.6 0 00-1.6 1.6v5.4H6.2A3.2 3.2 0 013 18v-7.82A3 3 0 014.05 7.9z"/>',
  ),
  bag(
    '<path fill="#000" fill-rule="evenodd" d="M7.4 6.2V5.7A2.9 2.9 0 0110.3 2.8h3.4a2.9 2.9 0 012.9 2.9v.5h1.7a3.2 3.2 0 013.2 3.2v1.95a24 24 0 01-7.9 1.93v-.58a1 1 0 00-1-1h-1.2a1 1 0 00-1 1v.58A24 24 0 012.5 11.35V9.4a3.2 3.2 0 013.2-3.2zm1.7 0h5.8v-.5a1.2 1.2 0 00-1.2-1.2h-3.4a1.2 1.2 0 00-1.2 1.2z"/><path fill="#000" d="M2.5 13.15a25.6 25.6 0 007.9 1.8v.55a1 1 0 001 1h1.2a1 1 0 001-1v-.55a25.6 25.6 0 007.9-1.8V17.4a3.2 3.2 0 01-3.2 3.2H5.7a3.2 3.2 0 01-3.2-3.2z"/>',
  ),
  plus('<path d="M12 4.5v15M4.5 12h15"/>', 1.55),
  houseLine(
    '<path d="M3.3 10.4a2.6 2.6 0 01.95-2L10.35 3.3a2.6 2.6 0 013.3 0l6.1 5.1a2.6 2.6 0 01.95 2v7.9a2.7 2.7 0 01-2.7 2.7H6a2.7 2.7 0 01-2.7-2.7z"/><path d="M9.3 21v-5.6a1.3 1.3 0 011.3-1.3h2.8a1.3 1.3 0 011.3 1.3V21"/>',
    1.55,
  ),
  bagLine(
    '<rect x="3" y="7.5" width="18" height="12.5" rx="3"/><path d="M8.5 7.5V6a2 2 0 012-2h3a2 2 0 012 2v1.5M3 12.5c5.5 2.6 12.5 2.6 18 0M12 13.6v1.6"/>',
    1.55,
  ),
  placeLine(
    '<path d="M12 21.2s-7-6-7-11.4a7 7 0 0114 0c0 5.400-7 11.400-7 11.400z"/><circle cx="12" cy="9.800" r="2.500"/>',
    1.55,
  ),
  clockLine('<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3.2 1.9"/>', 1.55),
  chevron('<path d="M9 5.5l6.5 6.5L9 18.5"/>', 2.1),
  arrowDown('<path d="M7 10l5 5 5-5"/>', 2.4),
  menu('<path d="M4 7h16M4 12h16M4 17h16"/>', 2),
  tabHouse(
    '<path fill="#000" fill-rule="evenodd" d="M10.1 2.7a2.95 2.95 0 013.8 0l6.4 5.45a2.95 2.95 0 011.05 2.25v8.65A2.95 2.95 0 0118.4 22H15v-6.5a1.5 1.5 0 00-1.5-1.5h-3A1.5 1.5 0 009 15.5V22H5.6a2.95 2.95 0 01-2.95-2.95V10.4A2.95 2.95 0 013.7 8.15z"/>',
  ),
  tabCard(
    '<rect x="2.3" y="4.5" width="19.4" height="15" rx="3.2"/><path d="M2.3 9.6h19.4"/>',
    1.55,
  ),
  tabClock(
    '<circle cx="12" cy="12" r="9.2"/><path d="M12 7v5l3.3 1.9"/>',
    1.55,
  ),
  tabPerson(
    '<circle cx="12" cy="7.2" r="4.4"/><path d="M20.3 21.2c-.5-3.7-4-6.1-8.3-6.100s-7.800 2.400-8.300 6.100"/>',
    1.55,
  );

  const HomeGlyph(this.body, [this.stroke]);

  final String body;
  final double? stroke;

  String get svg =>
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><g fill="none"'
      '${stroke == null ? '' : ' stroke="#000" stroke-width="$stroke" stroke-linecap="round" stroke-linejoin="round"'}'
      '>$body</g></svg>';
}
