# frozen_string_literal: true

require_relative "format_registration"
require "digest"
require "tmpdir"
require "fileutils"

module FormatScarp
  extend self
  RULE = Sigfactory::FormatArms

  # Scarp argument types describe the outer shape only, not encoder dispatch.
  def form(call)
    return :other_call unless call["method_name"] == "render"
    return :open unless call["keyword_splats"] == [] && call["arguments"] == []
    kw = call.fetch("keywords")
    return :template_options if (kw.keys - %w[action template partial formats layout locals status content_type]).empty?
    return :mixed if (kw.keys - %w[json plain html status content_type layout]).any?
    modes = kw.keys & %w[json plain html]
    return :mixed unless modes.one?
    mode = modes.first
    return mode.to_sym unless mode == "json"
    case kw.fetch(mode)
    when /\A::Hash\[/ then :json_hash
    when "untyped" then :json_unknown
    when "::String" then :json_string
    else :json_other
    end
  end

  def classify(node, file, blocked = {})
    return :missing_file unless file && file["status"] == "typed"
    body = node.children.last
    tail = body
    tail = tail.children.last while tail.type == :begin
    return :other unless tail.type == :block
    location = RULE.place(tail.children.first)
    records = file.fetch("calls").group_by do |c|
      %w[start end].flat_map { |k| c.fetch(k).values_at("line", "column") }
    end
    problems = []
    type = RULE.type(body, lambda do |key|
      entries = records[key]
      unless entries&.one?
        problems << :missing_or_duplicate
        next
      end
      call = entries.first
      decls = Array(call["method_decls"]).uniq
      if call["kind"] != "typed" || decls.size != 1 || call["chosen_by_untyped"] || call["untyped_branch"] || call["return_type"].to_s.empty?
        problems << :uncertain_call
      end
      if key == location
        problems << :dispatch unless decls == [RULE::MIME_RESPONDS]
      elsif call["return_type"].to_s.include?("untyped")
        blocked[key] = form(call)
        problems << (call["method_name"] == "render" ? :render : :other_call)
      end
      [call["return_type"].to_s, decls]
    end, %i[raise fail])
    return problems.uniq.sort.join("+") unless problems.empty?
    return :unsupported unless type
    row = file.fetch("results").select do |r|
      r["method_name"] == node.children.first.to_s && r["start"]["line"] == node.location.line
    end
    return :row_missing unless row.one?
    row.first["body_type"] == "untyped" ? (type == "::String" ? :string_candidate : :other_candidate) : :already_typed
  end

  def definitions(ast)
    entries = []
    stack = [ast]
    until stack.empty?
      n = stack.pop
      entries << n if n.type == :def
      stack.concat(n.children.grep(Parser::AST::Node))
    end
    entries
  end

  def run(root, generated)
    paths, status = Open3.capture2("git", "-C", root, "ls-files", "-z", "app", "lib")
    raise unless status.success?
    paths = paths.split("\0").grep(/\.rb\z/)
    raise "no source" if paths.empty?
    raise "dirty" unless system("git", "-C", root, "diff", "--quiet", "HEAD", "--", "app", "lib")
    paths.each do |path|
      raise "source mismatch" unless FileUtils.compare_file(File.join(root, path), File.join(generated, path))
    end
    sig = Dir.glob("sig/sigfactory/**/*.rbs", base: generated).sort
    raise "no generated signatures" if sig.empty?
    digest = Digest::SHA256.new
    sig.each { |f| digest << f << "\0" << File.binread(File.join(generated, f)) << "\0" }
    files = Dir.mktmpdir do |dir|
      output = File.join(dir, "calls.json")
      _, _, result = Open3.capture3("scarp", "check", "--format=json", "--calls", "--results",
                                     "--output=#{output}", chdir: generated)
      raise "check failed" unless [0, 1].include?(result.exitstatus)
      JSON.parse(File.read(output)).fetch("files").to_h { |f| [f.fetch("path"), f] }
    end
    rows = []
    methods = []
    sites = []
    owners = []
    paths.each do |path|
      text = File.read(File.join(root, path))
      parsed = Prism.parse(text)
      raise unless parsed.success?
      ast = nil
      parsed.value.breadth_first_search do |m|
        if m.is_a?(Prism::DefNode) && %i[base rss svg].include?(FormatRegistration.reason(m))
          ast ||= FormatOutput.parse(text)
          matches = definitions(ast).select do |n|
            n.type == :def && n.children.first == m.name && n.location.line == m.location.start_line
          end
          raise "ambiguous definition" unless matches.one?
          blocked = {}
          rows << classify(matches.first, files[path], blocked)
          yield path, matches.first, files[path], blocked, rows.last if block_given?
          unless blocked.empty?
            methods << blocked.values.uniq.sort.join("+")
            sites.concat(blocked.values)
            files[path].fetch("calls").each do |c|
              next unless c["method_name"] == "render"
              next unless blocked.key?(%w[start end].flat_map { |k| c.fetch(k).values_at("line", "column") })
              owners << (c["method_decls"] == ["::ActionController::Instrumentation#render"] ? :instrumentation : :other)
            end
          end
        end
        false
      end
    end
    { files: paths.size, signatures: digest.hexdigest, candidates: rows.size, results: rows.tally,
      blocked_methods: methods.tally, blocked_sites: sites.tally, render_declarations: owners.tally }
  end
end

if $PROGRAM_NAME == __FILE__
  abort "pass clean target and matching generated directory" unless ARGV.size == 2
  puts JSON.generate(FormatScarp.run(*ARGV))
end
