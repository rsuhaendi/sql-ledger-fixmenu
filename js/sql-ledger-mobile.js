/*=====================================================================
  SQL-Ledger ERP - mobile enhancer
  ---------------------------------------------------------------------
  Berjalan hanya di halaman yang dikirim ke perangkat HP/tablet
  (SL/Form.pm menyertakan file ini bersama konfigurasi SL_MOBILE).

  Tugasnya:
    - menambah navigasi bawah (Menu / Atas / Logout)
    - menandai tabel form agar ditumpuk, tabel daftar agar bisa digeser
    - merapikan tombol aksi (grid, warna primary/secondary/danger)
  Tidak ada ketergantungan library dan tidak menyentuh versi desktop.
=====================================================================*/

(function () {
  'use strict';

  var cfg = window.SL_MOBILE || {};

  function ready(fn) {
    if (document.readyState === 'loading') {
      document.addEventListener('DOMContentLoaded', fn);
    } else {
      fn();
    }
  }

  function each(collection, fn) {
    var list = [];
    var i;
    for (i = 0; i < collection.length; i++) {
      list.push(collection[i]);
    }
    for (i = 0; i < list.length; i++) {
      fn(list[i], i);
    }
  }

  function hasClass(el, name) {
    return (' ' + (el.className || '') + ' ').indexOf(' ' + name + ' ') !== -1;
  }

  function addClass(el, name) {
    if (!el || hasClass(el, name)) {
      return;
    }
    el.className = el.className ? el.className + ' ' + name : name;
  }

  function inside(el, className) {
    var node = el ? el.parentNode : null;
    while (node && node.nodeType === 1) {
      if (hasClass(node, className)) {
        return true;
      }
      node = node.parentNode;
    }
    return false;
  }

  function isVisible(el) {
    return !!(el.offsetWidth || el.offsetHeight || el.getClientRects().length);
  }

  /* ---------- ikon ---------- */

  function icon(paths) {
    return '<svg viewBox="0 0 24 24" fill="none" stroke-width="2" ' +
      'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + paths + '</svg>';
  }

  function iconMenu() {
    return icon('<path d="M4 6h16M4 12h16M4 18h16"/>');
  }

  function iconTop() {
    return icon('<path d="M12 19V5"/><path d="m5 12 7-7 7 7"/>');
  }

  function iconLogout() {
    return icon('<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/>' +
      '<path d="m16 17 5-5-5-5"/><path d="M21 12H9"/>');
  }

  /* ---------- navigasi bawah ---------- */

  function makeNavLink(href, iconHtml, label, extraClass) {
    var a = document.createElement('a');
    a.className = 'm-nav-item' + (extraClass ? ' ' + extraClass : '');
    a.href = href;
    a.innerHTML = iconHtml + '<span>' + label + '</span>';
    return a;
  }

  function buildNav() {
    if (document.querySelector && document.querySelector('.mobile-nav')) {
      return;
    }
    if (!cfg.menu && !cfg.logout) {
      return;
    }

    var nav = document.createElement('nav');
    nav.className = 'mobile-nav';
    nav.setAttribute('aria-label', 'Navigasi halaman');

    if (cfg.menu) {
      nav.appendChild(makeNavLink(cfg.menu, iconMenu(), 'Menu'));
    }

    var top = document.createElement('button');
    top.type = 'button';
    top.className = 'm-nav-item';
    top.innerHTML = iconTop() + '<span>Atas</span>';
    top.setAttribute('aria-label', 'Kembali ke atas');
    top.onclick = function () {
      var reduce = window.matchMedia &&
        window.matchMedia('(prefers-reduced-motion: reduce)').matches;
      if (!reduce && window.scrollTo) {
        try {
          window.scrollTo({ top: 0, behavior: 'smooth' });
          return;
        } catch (e) { /* browser lama */ }
      }
      window.scrollTo(0, 0);
    };
    nav.appendChild(top);

    if (cfg.logout) {
      nav.appendChild(makeNavLink(cfg.logout, iconLogout(), 'Logout', 'm-nav-logout'));
    }

    document.body.appendChild(nav);
  }

  /* ---------- analisa tabel ---------- */

  function nearestTable(el) {
    var node = el ? el.parentNode : null;
    while (node && node.nodeType === 1) {
      if (node.tagName === 'TABLE') {
        return node;
      }
      node = node.parentNode;
    }
    return null;
  }

  /* hitung hanya kontrol milik tabel ini, bukan tabel bersarang di dalamnya */
  function analyze(table) {
    var info = {
      rows: table.rows ? table.rows.length : 0,
      maxCells: 0,
      fields: 0,
      checkables: 0,
      submits: 0,
      links: 0,
      headings: 0
    };
    var controls = table.getElementsByTagName('input');
    var i, type;

    for (i = 0; i < controls.length; i++) {
      if (nearestTable(controls[i]) !== table) {
        continue;
      }
      type = (controls[i].type || 'text').toLowerCase();
      if (type === 'hidden') {
        continue;
      }
      if (type === 'checkbox' || type === 'radio') {
        info.checkables++;
      } else if (type === 'submit' || type === 'button' || type === 'reset') {
        info.submits++;
      } else {
        info.fields++;
      }
    }

    each(table.getElementsByTagName('select'), function (el) {
      if (nearestTable(el) === table) {
        info.fields++;
      }
    });
    each(table.getElementsByTagName('textarea'), function (el) {
      if (nearestTable(el) === table) {
        info.fields++;
      }
    });

    var rows = table.rows || [];
    for (i = 0; i < rows.length; i++) {
      if (rows[i].cells.length > info.maxCells) {
        info.maxCells = rows[i].cells.length;
      }
    }

    info.links = table.getElementsByTagName('a').length;
    info.headings = table.getElementsByTagName('th').length;

    return info;
  }

  function looksLikeList(info) {
    return info.maxCells >= 4 && info.fields === 0;
  }

  function isCheckMatrix(info) {
    return info.fields === 0 && info.checkables > 0 && info.maxCells >= 3;
  }

  function wrapScroll(table) {
    if (!table.parentNode || inside(table, 'm-scroll')) {
      return;
    }
    var wrap = document.createElement('div');
    wrap.className = 'm-scroll';
    table.parentNode.insertBefore(wrap, table);
    wrap.appendChild(table);
    addClass(table, 'm-scroll-table');
  }

  /* beri penanda geser hanya pada tabel yang memang lebih lebar */
  function markScrollable() {
    each(document.getElementsByClassName('m-scroll'), function (wrap) {
      var table = wrap.getElementsByTagName('table')[0];
      if (table && table.offsetWidth > wrap.clientWidth + 2) {
        addClass(wrap, 'm-scrollable');
      }
    });
  }

  function textOf(el) {
    return (el.textContent || el.innerText || '')
      .replace(/\s+/g, ' ').replace(/^\s+|\s+$/g, '');
  }

  /* Ubah tabel daftar sederhana menjadi kartu per baris supaya tidak
     terpotong di layar sempit. Batal bila strukturnya rumit. */
  function cardify(table, info) {
    if (info.maxCells < 2 || info.maxCells > 8) {
      return false;
    }

    var rows = table.rows;
    var header = null;
    var labels = [];
    var i, j, r, c;

    for (i = 0; i < rows.length; i++) {
      var cells = rows[i].cells;
      var hasTh = (' ' + (rows[i].className || '') + ' ').indexOf(' listheading ') !== -1;
      for (j = 0; j < cells.length; j++) {
        if (cells[j].tagName === 'TH' ||
            (' ' + (cells[j].className || '') + ' ').indexOf(' listheading ') !== -1) {
          hasTh = true;
        }
      }
      if (hasTh) {
        header = rows[i];
        break;
      }
    }
    if (!header) {
      return false;
    }

    for (c = 0; c < header.cells.length; c++) {
      if (header.cells[c].colSpan > 1) {
        return false;
      }
      labels.push(textOf(header.cells[c]));
    }
    if (!labels.length) {
      return false;
    }

    var dataRows = [];
    for (r = 0; r < rows.length; r++) {
      var row = rows[r];
      if (row === header || !row.cells.length) {
        continue;
      }

      if (row.cells.length === 1 && row.cells[0].colSpan > 1) {
        dataRows.push({ row: row, total: true });
        continue;
      }

      if (row.cells.length !== labels.length) {
        return false;
      }

      for (c = 0; c < row.cells.length; c++) {
        var cell = row.cells[c];
        if (cell.colSpan > 1 || cell.rowSpan > 1 ||
            cell.getElementsByTagName('table').length) {
          return false;
        }
      }
      dataRows.push({ row: row, total: false });
    }
    if (!dataRows.length) {
      return false;
    }

    var parent = table.parentNode;
    if (!parent) {
      return false;
    }

    /* pindahkan hidden input/script agar form tetap berfungsi */
    each(table.getElementsByTagName('input'), function (el) {
      if ((el.type || '').toLowerCase() === 'hidden') {
        parent.insertBefore(el, table);
      }
    });
    each(table.getElementsByTagName('script'), function (el) {
      parent.insertBefore(el, table);
    });

    var frag = document.createDocumentFragment();

    each(dataRows, function (entry) {
      var row = entry.row;
      var card = document.createElement('div');

      if (entry.total) {
        card.className = 'm-card m-card-total';
        card.innerHTML = row.cells[0].innerHTML;
      } else {
        card.className = 'm-card';
        for (c = 0; c < row.cells.length; c++) {
          var cell = row.cells[c];
          var content = cell.innerHTML;
          var hasStuff = textOf(cell) ||
            cell.getElementsByTagName('input').length ||
            cell.getElementsByTagName('select').length ||
            cell.getElementsByTagName('a').length ||
            cell.getElementsByTagName('img').length;
          if (!content || !hasStuff) {
            continue;
          }
          var line = document.createElement('div');
          line.className = 'm-card-line';

          var label = document.createElement('span');
          label.className = 'm-card-label';
          label.appendChild(document.createTextNode(labels[c] || '\u00a0'));
          line.appendChild(label);

          var value = document.createElement('span');
          value.className = 'm-card-value';
          value.innerHTML = content;
          line.appendChild(value);

          card.appendChild(line);
        }
      }

      frag.appendChild(card);
    });

    parent.insertBefore(frag, table);
    parent.removeChild(table);
    return true;
  }

  function directRows(table) {
    var rows = [];
    var children = table.children || [];
    var i, j;
    for (i = 0; i < children.length; i++) {
      if (children[i].tagName === 'TR') {
        rows.push(children[i]);
      } else if (children[i].tagName === 'TBODY' ||
                 children[i].tagName === 'THEAD' ||
                 children[i].tagName === 'TFOOT') {
        for (j = 0; j < children[i].children.length; j++) {
          if (children[i].children[j].tagName === 'TR') {
            rows.push(children[i].children[j]);
          }
        }
      }
    }
    return rows;
  }

  function markLayout(table) {
    addClass(table, 'm-layout');
    each(directRows(table), function (row) {
      row.style.display = 'block';
      if (!row.cells) {
        return;
      }
      each(row.cells, function (cell) {
        cell.style.display = 'block';
        cell.style.width = 'auto';
      });
    });
  }

  function markForm(table) {
    addClass(table, 'm-form');

    each(directRows(table), function (row) {
      row.style.display = 'block';

      var cell = row.cells && row.cells.length === 1 ? row.cells[0] : null;
      if (cell && cell.getElementsByTagName('table').length) {
        addClass(row, 'm-flat');
      }
      if (!row.cells) {
        return;
      }
      each(row.cells, function (td) {
        td.style.display = 'block';
        td.style.width = 'auto';
        if (inlineCandidate(td)) {
          addClass(td, 'm-inline-fields');
        }
      });
    });
  }

  function inlineCandidate(cell) {
    if (!cell || cell.getElementsByTagName('table').length ||
        cell.getElementsByTagName('br').length ||
        cell.getElementsByTagName('textarea').length) {
      return false;
    }

    var controls = cell.getElementsByTagName('input');
    var selects = cell.getElementsByTagName('select');
    var count = selects.length;
    var i, type;

    for (i = 0; i < controls.length; i++) {
      type = (controls[i].type || 'text').toLowerCase();
      if (type === 'hidden') {
        continue;
      }
      if (type === 'checkbox' || type === 'radio' || type === 'reset') {
        return false;
      }
      count++;
    }

    return count >= 2;
  }

  function enhanceTables() {
    var tables = document.getElementsByTagName('table');
    each(tables, function (table) {
      if (hasClass(table, 'm-form') || hasClass(table, 'm-scroll-table')) {
        return;
      }
      if (table.className && /login|mobile-nav/.test(table.className)) {
        return;
      }

      var info = analyze(table);

      if (inside(table, 'm-form') || inside(table, 'm-scroll')) {
        if (inside(table, 'm-scroll')) {
          addClass(table, 'm-inner');
        } else if (isCheckMatrix(info)) {
          addClass(table, 'm-checks');
        } else if (looksLikeList(info) || info.maxCells >= 4) {
          wrapScroll(table);
        } else {
          addClass(table, 'm-inner');
          addClass(table, 'm-inner-fixed');
        }
        return;
      }

      if (info.fields > 0) {
        if (info.rows > 8 && info.maxCells > 6 && info.links > info.fields * 3) {
          wrapScroll(table);
        } else {
          markForm(table);
        }
      } else if (isCheckMatrix(info)) {
        addClass(table, 'm-checks');
      } else if (looksLikeList(info) || (info.rows >= 6 && info.maxCells >= 3)) {
        if (!cardify(table, info)) {
          wrapScroll(table);
        }
      } else {
        markLayout(table);
      }
    });
  }

  /* ---------- tombol aksi ---------- */

  function isAction(el) {
    if (el.nodeType !== 1) {
      return false;
    }
    var tag = el.tagName;
    if (tag === 'BUTTON') {
      return true;
    }
    if (tag === 'INPUT') {
      var type = (el.type || '').toLowerCase();
      return type === 'submit' || type === 'button' || type === 'reset';
    }
    return tag === 'BR' || tag === 'SPAN' || tag === 'FONT' || tag === 'B';
  }

  function onlyActions(parent) {
    var kids = parent.children || [];
    var i;
    for (i = 0; i < kids.length; i++) {
      if (!isAction(kids[i])) {
        return false;
      }
    }
    return true;
  }

  function classifyButton(el) {
    var text = (el.value || el.textContent || '').toLowerCase();
    if (/(delete|void|hapus|batal|cancel|exit|keluar|logout)/.test(text)) {
      addClass(el, 'm-btn-danger');
      return 'danger';
    }
    if (/(print|cetak|preview|back|kembali|close|tutup|reset|clear|filter|schedule|jadwal)/.test(text)) {
      addClass(el, 'm-btn-secondary');
      return 'secondary';
    }
    if (/(update|save|post|submit|process|proses|continue|lanjut|ok|yes|ya|login|search|cari|tambah|simpan|kirim)/.test(text)) {
      addClass(el, 'm-btn-primary');
      return 'primary';
    }
    return 'unknown';
  }

  function nextElement(node) {
    node = node ? node.nextSibling : null;
    while (node && node.nodeType !== 1) {
      node = node.nextSibling;
    }
    return node;
  }

  function enhanceButtons() {
    var selector = 'input[type=submit], input[type=button], input[type=reset], button';
    var buttons = document.querySelectorAll(selector);

    each(buttons, function (el) {
      if (!inside(el, 'mobile-nav')) {
        classifyButton(el);
      }
    });

    /* kelompokkan tombol berurutan menjadi grid aksi */
    each(buttons, function (el) {
      if (inside(el, 'mobile-nav') || inside(el, 'm-actions')) {
        return;
      }
      var run = [el];
      var next = nextElement(el);
      while (next && isAction(next)) {
        run.push(next);
        next = nextElement(next);
      }
      if (run.length < 2) {
        return;
      }

      var wrap = document.createElement('div');
      wrap.className = 'm-actions';
      el.parentNode.insertBefore(wrap, el);
      each(run, function (btn, i) {
        wrap.appendChild(btn);
        if (i > 0 && !hasClass(btn, 'm-btn-danger') &&
            !hasClass(btn, 'm-btn-secondary') && !hasClass(btn, 'm-btn-primary')) {
          addClass(btn, 'm-btn-secondary');
        }
      });
    });

    /* sisa tombol di sel aksi (tanpa wrapper) */
    each(buttons, function (el) {
      if (inside(el, 'mobile-nav')) {
        return;
      }
      var parent = el.parentNode;
      if (!parent || parent.tagName === 'BODY' || hasClass(parent, 'm-actions')) {
        return;
      }
      if (onlyActions(parent)) {
        addClass(parent, 'm-actions');
      }
    });
  }

  ready(function () {
    if (!document.body) {
      return;
    }
    addClass(document.body, 'm-page');
    buildNav();
    enhanceTables();
    enhanceButtons();
    markScrollable();
  });

})();
