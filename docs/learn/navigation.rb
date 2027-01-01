# frozen_string_literal: true

# Add the same navigation as the dashboard after Dialogue builds the chats.
require_relative "../../verification/metrics/dashboard"

# Dialogue renders README links on the index, but treats its lines as prose.
# Use the lesson's cast and bubble styles without loading presentation mode.
def introduction(html, language)
  cast = JSON.parse(File.read(File.join(__dir__, language, "dialogue.json"))).fetch("cast")
  html.sub(%r{<div class="series-intro">(.*?)</div>}m) do
    rows = Regexp.last_match(1).lines.map do |line|
      match = line.strip.match(%r{\A<p><strong>([^<]+)</strong>: (.+)</p>\z})
      abort "Expected a speaker in #{language}/README.md: #{line}" unless match

      name, words = match.captures
      actor = cast.fetch(name)
      <<~HTML
        <div class="line #{actor.fetch('side')} first last" style="--actor:#{actor.fetch('color', 'var(--right)')}">
          <span class="avatar" aria-hidden="true">#{name[0]}</span>
          <div class="say"><span class="name">#{name}</span><div class="bubble"><p>#{words}</p></div></div>
        </div>
      HTML
    end
    %(<div class="intro-chat">#{rows.join}</div>)
  end
end

# Keep each course independent even though Dialogue emits a single sequence.
def courses(html, file, ja)
  groups = [
    ["main", "the-typo", "a-promise", ja ? "本編" : "Main series"],
    ["rbs", "rbs-first", "tuples-and-records", ja ? "RBS 基礎編" : "RBS Basics"],
    ["lean", "lean-first", "lean-induction", ja ? "Lean 基礎編" : "Lean Basics"],
    ["proofs", "reuse-a-theorem", "axioms-and-facts", "RBS × Lean"],
    ["cases", "prove-a-contract", "what-proofs-rest-on", ja ? "実例集" : "Case studies"]
  ]
  if file == "index.html"
    links = groups.map do |id, first, _, label|
      start = %(<li><a href="#{first}.html">)
      heading = %(<h2 class="course" id="#{id}">#{label}</h2>)
      if id == "main"
        html.sub!('<ul class="threads">', %(#{heading}<ul class="threads">))
      else
        html.sub!(start, %(</ul>#{heading}<ul class="threads">#{start})) or abort "Missing #{first}"
      end
      %(<a href="##{id}">#{label}</a>)
    end
    html.sub!('</h1>', %(</h1><nav class="courses" aria-label="#{ja ? 'コース' : 'Courses'}">#{links.join}</nav>))
  else
    groups.each do |id, first, last, label|
      direction = file == "#{first}.html" ? "prev" : "next"
      next unless file == "#{first}.html" || file == "#{last}.html"

      html.sub!(%r{<a class="nav #{direction}"[^>]*>.*?</a>}m,
                %(<a class="nav #{direction}" href="./##{id}"><small>#{ja ? '目次' : 'Contents'}</small>#{label}</a>))
    end
  end
end

out = ARGV.fetch(0)

%w[en ja].each do |language|
  ja = language == "ja"
  folder = ja ? File.join(out, "ja") : out
  nav = Dashboard.navigation(home: ja ? "../../ja/" : "../", icon: "assets/sigfactory.svg", learn: "./")
  if ja
    nav, missing = Japanese.page(nav)
    abort "Missing navigation translations: #{missing.join(', ')}" unless missing.empty?
  end
  FileUtils.cp(File.join(__dir__, "../sigfactory.svg"), File.join(folder, "assets"))
  FileUtils.cp(File.join(__dir__, "../manager.png"), File.join(folder, "assets"))
  FileUtils.cp(File.join(__dir__, "navigation.js"), File.join(folder, "assets"))
  style = Dashboard::NAV_STYLE + File.read(File.join(__dir__, "navigation.css"))
  File.write(File.join(folder, "assets/navigation.css"), style)

  Dir.glob("*.html", base: folder).each do |file|
    path = File.join(folder, file)
    html = File.read(path)
    next if html.include?('http-equiv="refresh"')

    # Dialogue splits the series label and topic on a colon. Keep that
    # split for the build, then show the topic in parentheses everywhere.
    opening, closing = ja ? ["（", "）"] : [" (", ")"]
    number = ja ? /第\d+話/ : /Chat \d+/
    html.gsub!(%r{(#{number})</small><strong>([^<]+)</strong>}) do
      "#{$1}</small><strong>#{opening}#{$2}#{closing}</strong>"
    end
    html.sub!("<body ", %(<body id="top" ))
    html.gsub!(%r{<(title|h1)>([^<]*#{number}): ([^<]+)</\1>}) do
      tag, series, topic = Regexp.last_match.captures
      text = "#{series}#{opening}#{topic}#{closing}"
      tag == "title" ? "<title>#{text}</title>" : %(<h1><a href="#top">#{text}</a></h1>)
    end

    # Keep the same lesson when the reader switches languages.
    links = nav.sub(Dashboard.switch(language), Dashboard.switch(language, file: file))
    label = ja ? "メニュー" : "Menu"
    links.sub!("</strong>", %(</strong><button class="menu-toggle" popovertarget="learn-menu" aria-label="#{label}"><span></span></button>))
    html.sub!("</head>", %(<script type="module" src="assets/navigation.js"></script>\n</head>))
    html.sub!("</head>", %(<link rel="stylesheet" href="assets/navigation.css">\n</head>))
    if file == "index.html"
      html = introduction(html, language)
      html.sub!(%r{<header class="bar">.*?</header>}m, "")
      html.sub!(%r{<h2 class="series-title">(.*?)</h2>}m) { %(<h1 class="series-title">#{$1}</h1>) }
    end
    courses(html, file, ja)
    abort "Missing body in #{path}" unless html.sub!(/<body[^>]*>/) { |body| "#{body}\n<header class=\"site-header\">#{links}</header>" }
    abort "Missing body end in #{path}" unless html.sub!("</body>", %(<footer><img class="site-manager" src="assets/manager.png" alt="" loading="lazy"></footer>\n</body>))
    File.write(path, html)
  end
end
