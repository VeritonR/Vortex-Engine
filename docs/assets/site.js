// Vortex Engine - GitHub Pages site

(function () {
	// ------------------------------------------------------------------ menu on small screens
	var toggle = document.querySelector('.menu-toggle');
	var nav = document.querySelector('.nav');
	if (toggle && nav) {
		toggle.addEventListener('click', function () {
			var open = nav.classList.toggle('open');
			toggle.setAttribute('aria-expanded', open ? 'true' : 'false');
		});
	}

	var sidebar = document.querySelector('.sidebar');
	var sidebarToggle = document.querySelector('.sidebar-toggle');
	if (sidebar && sidebarToggle) {
		sidebarToggle.addEventListener('click', function () {
			sidebar.classList.toggle('open');
		});
		sidebar.addEventListener('click', function (event) {
			if (event.target.tagName === 'A') sidebar.classList.remove('open');
		});
	}

	// ------------------------------------------------------------------ titles in the game's bold letters (img/alphabet.webp: 64x88 each)
	var LETTERS = "abcdefghijklmnopqrstuvwxyz0123456789&-+/()'!?.,:";
	var WIDTHS = [55, 46, 55, 54, 43, 44, 54, 45, 44, 54, 44, 41, 57, 45, 51, 46, 52, 47, 49, 45, 45, 54, 58, 55, 55, 52, 45, 32, 47, 42, 43, 52, 51, 51, 42, 46, 47, 48, 51, 56, 38, 38, 28, 24, 45, 18, 30, 23];
	document.querySelectorAll('.abc').forEach(function (title) {
		var text = title.textContent;
		var said = document.createElement('span'); // what a screen reader, a search and a copy get
		said.className = 'sr';
		said.textContent = text;
		title.textContent = '';
		text.toLowerCase().split(' ').forEach(function (word) {
			var box = document.createElement('span');
			box.className = 'word';
			box.setAttribute('aria-hidden', 'true');
			word.split('').forEach(function (letter) {
				var index = LETTERS.indexOf(letter);
				if (index < 0) return;
				var picture = document.createElement('i');
				picture.style.setProperty('--n', index);
				picture.style.setProperty('--w', WIDTHS[index]);
				box.appendChild(picture);
			});
			title.appendChild(box);
		});
		title.appendChild(said);
		title.classList.add('ready');
	});

	// ------------------------------------------------------------------ the features, one tab each like the options menu
	var options = document.querySelector('.options');
	if (options) {
		var panels = Array.prototype.slice.call(options.querySelectorAll('.panel'));
		var tabs = document.createElement('div');
		tabs.className = 'tabs';
		tabs.setAttribute('role', 'tablist');
		var show = function (index, focus) {
			panels.forEach(function (panel, i) {
				var tab = tabs.children[i];
				panel.hidden = i !== index;
				tab.setAttribute('aria-selected', i === index ? 'true' : 'false');
				tab.tabIndex = i === index ? 0 : -1;
				if (i !== index) return;
				if (focus) tab.focus({preventScroll: true});
				tabs.scrollLeft = tab.offsetLeft - tabs.offsetLeft - (tabs.clientWidth - tab.offsetWidth) / 2;
			});
		};
		panels.forEach(function (panel, i) {
			var tab = document.createElement('button');
			tab.type = 'button';
			tab.id = 'tab-' + panel.id;
			tab.textContent = panel.getAttribute('data-tab');
			tab.setAttribute('role', 'tab');
			tab.setAttribute('aria-controls', panel.id);
			tab.addEventListener('click', function () { show(i); });
			panel.setAttribute('role', 'tabpanel');
			panel.setAttribute('aria-labelledby', tab.id);
			tabs.appendChild(tab);
		});
		tabs.addEventListener('keydown', function (event) {
			var step = event.key === 'ArrowRight' ? 1 : event.key === 'ArrowLeft' ? -1 : 0;
			if (!step) return;
			event.preventDefault();
			show((panels.findIndex(function (panel) { return !panel.hidden; }) + step + panels.length) % panels.length, true);
		});
		options.insertBefore(tabs, panels[0]);
		options.classList.add('ready');

		// a link to one of them (index.html#android, index.html#extra-keys) opens its tab
		var fromAddress = function () {
			var target = location.hash.length > 1 && document.getElementById(decodeURIComponent(location.hash.slice(1)));
			var index = panels.findIndex(function (panel) { return target && panel.contains(target); });
			if (index < 0) return false;
			show(index);
			target.scrollIntoView();
			return true;
		};
		window.addEventListener('hashchange', fromAddress);
		if (!fromAddress()) show(0);
	}

	// ------------------------------------------------------------------ code: colors and a copy button
	var KEYWORDS = {
		lua: 'function end if then else elseif for in do while repeat until return local and or not nil true false break',
		haxe: 'function var final if else for in while do return new true false null this import class extends static public private override switch case default break continue try catch throw',
		json: 'true false null'
	};

	function escapeHtml(text) {
		return text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
	}

	function highlight(code, language) {
		var words = (KEYWORDS[language] || KEYWORDS.lua).split(' ');
		var comment = language === 'lua' ? '--[^\\n]*' : '//[^\\n]*';
		var pattern = new RegExp('(' + comment + ')|("(?:[^"\\\\\\n]|\\\\.)*"|\'(?:[^\'\\\\\\n]|\\\\.)*\')|(\\b\\d+(?:\\.\\d+)?\\b)|([A-Za-z_][A-Za-z0-9_]*)(?=\\s*\\()|([A-Za-z_][A-Za-z0-9_]*)', 'g');
		var out = '';
		var last = 0;
		var match;
		while ((match = pattern.exec(code)) !== null) {
			out += escapeHtml(code.slice(last, match.index));
			if (match[1]) out += '<span class="tok-comment">' + escapeHtml(match[1]) + '</span>';
			else if (match[2]) out += '<span class="tok-string">' + escapeHtml(match[2]) + '</span>';
			else if (match[3]) out += '<span class="tok-number">' + match[3] + '</span>';
			else if (match[4]) out += words.indexOf(match[4]) >= 0 ? '<span class="tok-keyword">' + match[4] + '</span>' : '<span class="tok-func">' + match[4] + '</span>';
			else out += words.indexOf(match[5]) >= 0 ? '<span class="tok-keyword">' + match[5] + '</span>' : match[5];
			last = pattern.lastIndex;
		}
		return out + escapeHtml(code.slice(last));
	}

	document.querySelectorAll('pre > code').forEach(function (block) {
		var language = (block.className.match(/language-(\w+)/) || [])[1];
		var text = block.textContent;
		if (language && language !== 'text') block.innerHTML = highlight(text, language);

		var button = document.createElement('button');
		button.className = 'copy-button';
		button.type = 'button';
		button.textContent = 'Copy';
		button.addEventListener('click', function () {
			var done = function () {
				button.textContent = 'Copied!';
				button.classList.add('done');
				setTimeout(function () { button.textContent = 'Copy'; button.classList.remove('done'); }, 1400);
			};
			if (navigator.clipboard) navigator.clipboard.writeText(text).then(done, function () {});
		});
		block.parentNode.appendChild(button);
	});

	window.addEventListener('load', function () {
		setTimeout(function () { document.documentElement.classList.add('smooth'); }, 300);
	});

	// ------------------------------------------------------------------ search (the Lua API page)
	var search = document.querySelector('.search');
	var empty = document.querySelector('.search-empty');
	if (search) {
		search.addEventListener('input', function () {
			var query = search.value.trim().toLowerCase();
			var shown = 0;
			document.querySelectorAll('.docs-section').forEach(function (section) {
				var entries = section.querySelectorAll('.fn');
				if (entries.length === 0) {
					section.style.display = query ? 'none' : '';
					return;
				}
				var any = false;
				entries.forEach(function (entry) {
					var match = !query || entry.textContent.toLowerCase().indexOf(query) >= 0;
					entry.style.display = match ? '' : 'none';
					if (match) { any = true; shown++; }
				});
				section.style.display = any ? '' : 'none';
			});
			if (empty) empty.style.display = (query && shown === 0) ? 'block' : 'none';
		});
	}

	// ------------------------------------------------------------------ the section being read, lit in the sidebar
	var links = document.querySelectorAll('.sidebar a[href^="#"]');
	if (links.length && 'IntersectionObserver' in window) {
		var byId = {};
		links.forEach(function (link) { byId[link.getAttribute('href').slice(1)] = link; });
		var observer = new IntersectionObserver(function (entries) {
			entries.forEach(function (entry) {
				if (!entry.isIntersecting) return;
				var link = byId[entry.target.id];
				if (!link) return;
				links.forEach(function (other) { other.classList.remove('current'); });
				link.classList.add('current');
			});
		}, { rootMargin: '-80px 0px -70% 0px' });
		Object.keys(byId).forEach(function (id) {
			var target = document.getElementById(id);
			if (target) observer.observe(target);
		});
	}
})();
