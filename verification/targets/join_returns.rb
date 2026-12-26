# frozen_string_literal: true

require "rbs"
require "json"
require "digest"
require_relative "case_returns"

# The constructor replay already checks the digest of the entire Ruby
# tree. Bind the three runtime probe sites to their exact tail expressions.
module JoinReturns
  SITES = {
    "GithubUrlFromBasePathLine#to_github" =>
      ["app/models/github_url_from_base_path_line.rb", 13, :file, 'File.join(@base, "blob", @commit_sha, @path, "#L#{@line}")'],
    "Repo#repo_path" => ["app/models/repo.rb", 217, :file, 'File.join "repos", path'],
    "DocsDoctor::Loader#path" =>
      ["lib/docs_doctor/loader.rb", 25, :array, '[__dir__, "parsers", lang, name_extension].join("/")']
  }.freeze
  CONTRACTS = {
    file: ["File", :singleton, "::File.join", "singleton(::File)", "(*join_path) -> String"],
    array: ["Array", :instance, "::Array#join", "::Array[untyped]", "(?string? separator) -> String"]
  }.freeze
  module_function

  def declaration(kind)
    owner, scope, = CONTRACTS.fetch(kind)
    file = RBS::EnvironmentLoader::DEFAULT_CORE_ROOT / "#{owner.downcase}.rbs"
    declarations = RBS::Parser.parse_signature(file.read).last
    joins = declarations.grep(RBS::AST::Declarations::Class).select { _1.name.to_s == owner }
      .flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
      .select { _1.name == :join && _1.kind == scope }
    raise "ambiguous core join" unless joins.one? && !joins.first.overloading? && joins.first.overloads.one?

    joins.first.overloads.first.method_type.to_s
  end

  def check(kind, calls, sample, signature)
    _, _, target, receiver, contract = CONTRACTS.fetch(kind)
    return "core_declaration" unless signature == contract
    return "ambiguous_site" unless calls.one?

    call = calls.first
    return "dispatch" unless call.values_at("kind", "name", "receiver_type", "reached") == ["typed", "join", receiver, [target]]
    return "arguments" unless call.fetch("keywords").empty? && call.fetch("spread").nil?
    return "no_native_return" unless sample == { "events" => %w[c_call c_return], "string" => true }

    nil
  end

  def candidates(app, trace, all, probe)
    saved = JSON.load_file(File.join(app, ".sigfactory/results.json")).fetch("methods")
    rounds = trace.fetch("rounds")
    raise "missing join rounds" unless rounds["equal"] == true && rounds.fetch("methods").size == 2

    accepted = {}
    blocked = {}
    SITES.each do |key, (path, line, kind, body)|
      source = File.readlines(File.join(app, path))
      raise "unexpected tail" unless source.fetch(line - 1).strip == body &&
        source.fetch(line - 2).strip == "def #{key.split('#').last}" && source.fetch(line).strip == "end"

      calls = trace.fetch("joins").select { _1.values_at("path", "line") == [path, line] }
      sample = probe.fetch("sites").fetch(key)
      signature = declaration(kind)
      reason = check(kind, calls, sample, signature)
      if reason
        blocked[key] = reason
        next
      end
      results = [*rounds["methods"], saved].map { CaseReturns.decision(_1, key) }
      raise "unstable join result" if results.include?(nil)
      raise "join emission" unless all[key] == [["() ?{ (?) -> untyped } -> ::String"]]

      accepted[key] = { join: kind, reached: calls.first.fetch("reached"), declaration: signature,
                        events: sample.fetch("events"), results: results, source: "#{path}:#{line}" }
    end
    [accepted, blocked]
  end
end
