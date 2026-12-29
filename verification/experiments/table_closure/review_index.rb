# frozen_string_literal: true

require "cgi"
require_relative "withdrawal"
require_relative "nil_sites"

# Local, private inventory. Never merge obligations by similar wording.
module ReviewIndex
  module_function

  def section(row, match)
    return "Library" if row.fetch("source") == "library"
    if match
      return "Other missing methods" unless match.fetch(:nullable)
      return "Optional local receivers" if match[:kind] == "Prism::LocalVariableReadNode"
      return "Optional field receivers" if match[:kind] == "Prism::InstanceVariableReadNode"
      return "Other optional receivers"
    end
    row.fetch("site").empty? ? "Application-wide" : "Other located assumptions"
  end

  def escape(value) = CGI.escapeHTML(value.to_s)

  def page(name, roots, sites)
    ids = roots.map { _1.fetch("id") }
    raise "Invalid keys" unless ids.uniq == ids && ids.all? { _1.match?(/\A[a-f0-9]{64}\z/) }
    index = sites.to_h { [_1.fetch(:id), _1] }
    raise "Unpaired sites" unless index.size == sites.size && (index.keys - ids).empty?
    groups = roots.group_by { section(_1, index[_1["id"]]) }.sort
    title = "#{escape(name)} · Test-enabled review"
    top = groups.each_with_index.map do |(label, rows), i|
      %(<a href="#g#{i}">#{escape(label)} (#{rows.size})</a>)
    end
    body = groups.each_with_index.map do |(label, rows), i|
      items = rows.sort_by { |r| [-(r.fetch("count") || -1), r.fetch("site"), r.fetch("id")] }.map do |row|
        id = row.fetch("id")
        location = row.fetch("site")
        hint = index.dig(id, :origin)
        origin = hint ? "<p>Candidate assignment at byte #{Integer(hint[1])} of this file. Check for later writes.</p>" : ""
        <<~HTML
          <article id="r#{id}">
          <small>#{escape(row.fetch("status"))} · #{escape(location.empty? ? "No single site" : location)} · #{row.fetch("count") ? "#{Integer(row.fetch("count"))} reported" : "Count unavailable"}</small>
          <h3>#{escape(row.fetch("premise"))}</h3>
          <p>#{escape(row.fetch("check"))}</p>#{origin}
          <details><summary>Original record</summary><pre>#{escape(JSON.pretty_generate(row))}</pre></details>
          </article>
        HTML
      end
      %(<section id="g#{i}"><h2>#{escape(label)} · #{rows.size}</h2>#{items.join}</section>)
    end
    <<~HTML
      <!doctype html><html lang="en"><meta charset="utf-8">
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <meta http-equiv="Content-Security-Policy" content="default-src 'none';style-src 'unsafe-inline'">
      <title>#{title}</title>
      <style>body{font:16px/1.55 system-ui;color:#17344a;max-width:55rem;margin:auto;padding:2rem;overflow-wrap:anywhere}
      h1,h2{line-height:1.25}h3{font-size:1rem;margin:.4rem 0}small,a,summary{color:#076564}
      nav{display:flex;gap:1rem;flex-wrap:wrap}article{border-top:1px solid #bad0db;padding:1rem 0}
      pre{white-space:pre-wrap;background:#edf5f9;padding:1rem}summary{cursor:pointer}</style>
      <h1>#{title}</h1><p>#{ids.size} CLI records · #{roots.count { _1["status"] == "open" }} open</p>
      <p>Private baseline. Sections help navigation only. A shared assignment does not discharge any record.
      Experimental assumptions and source omissions are tracked separately in REVIEW.md and TESTS.md.</p>
      <nav>#{top.join}</nav>#{body.join}</html>
    HTML
  end
end

if $PROGRAM_NAME == __FILE__
  name, project, source, output = ARGV
  roots = Withdrawal.premises(source)
  page = ReviewIndex.page(name, roots, NilSites.link(project, roots))
  raise "Missing records" unless page.scan(/<article id="r([a-f0-9]+)">/).flatten.sort == roots.map { _1["id"] }.sort
  File.open(output, File::WRONLY | File::CREAT | File::EXCL, 0600) { _1.write(page) }
end
