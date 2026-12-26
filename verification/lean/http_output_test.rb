# frozen_string_literal: true

# Pass the lib directory of the Generate revision under test.
# main does not hold the rule (YieldInputs), so a run with no revision has
# nothing to test.
if ARGV.empty?
  puts "skipped: name the lib directory of a revision that has Sigfactory::YieldInputs"
  exit
end
require File.join(File.expand_path(ARGV.fetch(0)), "sigfactory")
require "tmpdir"
require "fileutils"
require_relative "../../test/shop_facts"

source = <<~RUBY
  class Checkout
    private
    def relay_http(http, req)
      http.request(req) do |v|
        if v.is_a?(Net::HTTPSuccess)
          nil
        else
          yield v
        end
      end
    end
  end
RUBY
dir = ShopFacts.dir
facts = Sigfactory::Facts.load(File.join(dir, Sigfactory::Workspace::FACTS))
loader = RBS::EnvironmentLoader.new
(facts.libraries&.loaded || []).each { loader.add(library: _1, version: nil) }
declared = Sigfactory::Declarations.read(dir, [loader])
owner = facts.namespaces.find { _1.name == "Checkout" } or raise
param = Sigfactory::Facts::Parameter.new(kind: "req", name: "http")
method = Sigfactory::Facts::Method.new(name: "relay_http", singleton: false, visibility: "private", parameters: [param, param.with(name: "req")])
updated = owner.with(defined_methods: owner.defined_methods + [method])
facts = facts.with(namespaces: facts.namespaces.map { _1 == owner ? updated : _1 })
def decode(text)
  decls = RBS::Parser.parse_signature(text).last.select { _1.name.to_s.delete_prefix("::") == "Checkout" }
  methods = decls.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select { _1.name == :relay_http }
  return "none" unless methods.one?
  m = methods.first
  return "none" unless m.kind == :instance && m.overloads.one? && !m.overloading?
  mt = m.overloads.first.method_type
  b = mt.block
  return "none" unless b && !b.self_type && mt.type_params.empty?
  types = [mt.type, b.type].map do |f|
    return "none" unless f.is_a?(RBS::Types::Function) && f.optional_positionals.empty? &&
      f.trailing_positionals.empty? && !f.rest_positionals && f.required_keywords.empty? &&
      f.optional_keywords.empty? && !f.rest_keywords
    f.required_positionals.map { _1.type.to_s }
  end
  return "none" unless types == [%w[::Net::HTTP ::Net::HTTPRequest], ["::Net::HTTPResponse"]]
  "(some ⟨#{b.required}, [1]⟩)"
end

Dir.mktmpdir do |tmp|
  lines = ["import YieldSplit", "import YieldRecheck", "open Sigfactory.YieldOutput Sigfactory.YieldRecheck"]
  File.write(File.join(tmp, "Steepfile"), "target :app do\n  check 'a.rb'\n  signature 'a.rbs'\nend\n")
  File.write(File.join(tmp, "a.rb"), source)
  File.write(File.join(tmp, "a.rbs"), <<~RBS)
    class Checkout
      private
      def relay_http: (Net::HTTP, Net::HTTPRequest) ?{ (?) -> untyped } -> untyped
    end
  RBS
  seed = File.read(File.join(tmp, "a.rbs"))
  sites = Sigfactory::YieldInputs.scan("a.rb" => source)
  [Sigfactory::Project, Sigfactory::ScarpProject].each do |engine|
    File.write(File.join(tmp, "a.rbs"), seed)
    project = engine.new(tmp)
    project.reading(["net-http"])
    results = project.results(["a.rb"])
    calls = project.calls(["a.rb"])
    inputs = Sigfactory::YieldInputs.decide(sites, results, calls)
    raise unless inputs == {"::Checkout#relay_http" => "::Net::HTTPResponse"}
    params = {"http" => "::Net::HTTP", "req" => "::Net::HTTPRequest"}.map do |name, type|
      Sigfactory::Parameters::Decision.new("::Checkout", "relay_http", name, type, nil)
    end
    tables = Hash.new { |h, key| h[key] = {} }
    [params, params.take(1), params.drop(1), []].product([{}, inputs]).each do |ds, blocks|
      ok = ds == params && blocks == inputs
      data = Sigfactory::Results::NONE.with(block_inputs: blocks, parameters: ds)
      text = Sigfactory::Signatures.of(facts, declared, [], [], data).fetch("checkout.rbs")
      lines << "#guard check [1] false #{decode(text)} == #{ok}"
      line = text.lines.grep(/relay_http/).fetch(0)
      File.write(File.join(tmp, "a.rbs"), "class Checkout\n#{line}end\n")
      replay = engine.new(tmp)
      replay.reading(["net-http"])
      again = Sigfactory::YieldInputs.decide(sites, replay.results(["a.rb"]), replay.calls(["a.rb"]))
      raise unless [inputs, {}].include?(again)
      tables[ds][!blocks.empty?] = !again.empty?
      next unless ok
      puts "#{engine}: #{text.lines.grep(/relay_http/).first.strip}"
      ["?{ (::Net::HTTPResponse)", "{ (::String)"].each do |replacement|
        changed = text.sub("{ (::Net::HTTPResponse)", replacement)
        lines << "#guard !(check [1] false #{decode(changed)})"
      end
    end
    tables.each do |ds, row|
      expected = ds.include?(params.first)
      table = "(⟨#{row.fetch(false)}, #{row.fetch(true)}⟩ : Table)"
      lines << "#guard step #{table} false == #{expected}"
      lines << "example : ∃ b, ∀ seed n, run #{table} seed (n+1) = b := (uniqueStable _).mp rfl"
    end
  end
  %w[YieldSource YieldOutput YieldBranch YieldSplit YieldRecheck].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), tmp) }
  file = File.join(tmp, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({"SIGFACTORY_LEAN_CACHE" => tmp}, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
