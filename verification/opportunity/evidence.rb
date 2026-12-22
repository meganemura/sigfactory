# frozen_string_literal: true

# Two guesses that a reader of Ruby makes, and how often they are right:
#
#   named  a variable or a parameter named after a model of the app holds a
#          record of that model: `user` and `@user` hold a User.
#   used   a value on which the code calls names that one class of the app
#          alone answers holds an object of that class.
#
# ordinary.rb writes them as types. This file also holds them against the
# types that the rounds derived without them:
#
#   ruby evidence.rb <app> [<app> ...]
#
# <app> is the root of an app after a run, with the checker's document of
# the run beside it as <app>.json. A guess is right when the derived type,
# without nil and without the mark of a record not saved yet, is the guess.
# The rows of `receivers` ask the first question of every variable that a
# call is made on, locals and block parameters among them.
#
# Boundary: it reads the facts, the kept decisions, and the app's texts.
# It is a measure of a habit, never a premise.
require "json"
require "prism"
require "set"

class OpportunityEvidence
  # Names that many classes answer say nothing about which one it is.
  COMMON = [Object, Array, Hash, String, Integer, Symbol, Time, NilClass, Proc, Module].flat_map(&:public_instance_methods).to_set.merge(
    %i[id save save! update update! destroy destroy! reload valid? errors persisted? new_record? changed? attributes attributes= to_param touch
       created_at updated_at blank? present? presence try to_json as_json html_safe name title url path body email count where find find_by order limit
       pluck exists? joins includes first last each map call perform result params headers request response status type data value user]
  ).freeze

  RECORD = %i[update delete slice select count size length empty? any? then].freeze # a record answers these, or its relation does
  DATA = [Array, Hash, String].flat_map { _1.public_instance_methods - Object.public_instance_methods }.to_set.subtract(RECORD).freeze

  attr_reader :models

  def initialize(root)
    @root = root
    facts = JSON.parse(File.read(File.join(root, ".sigfactory/facts.json"), encoding: "UTF-8"))
    @models = {} # the name a variable takes from a model => the model, nil where two share it
    facts["models"].each do |model|
      short = underscore(model["name"].split("::").last)
      @models[short] = @models.key?(short) ? nil : model["name"]
    end
    # `username` and `category` are as often the text of a column.
    facts["models"].each { |model| model["attributes"].each { |each| @models.delete(each["name"]) } }
    @answers = answers(facts)
    @calls = uses
  end

  # A name says nothing where the code reads the value as a text, a hash, or
  # a list: `message["text"]` in an importer is a line of a file.
  def named(name, place = nil)
    model = @models[name.to_s.delete_prefix("@")] or return
    called = @calls.fetch(place, []).uniq.select { DATA.include?(_1) } - @answers.fetch(model, Set.new).to_a
    "::#{model}" if called.empty?
  end

  # The one class that answers every telling name called on the variable
  # of the class, or on the parameter of the method.
  def used(place)
    names = @calls.fetch(place, []).reject { COMMON.include?(_1) }.uniq
    return if names.empty?

    found = @answers.select { |_, answered| names.all? { answered.include?(_1) } }.keys
    "::#{found.first}" if found.one?
  end

  private

  def underscore(name) = name.gsub(/([a-z\d])([A-Z])/, '\1_\2').downcase

  def answers(facts)
    spaces = facts["namespaces"].to_h { [_1["name"], _1] }
    own = lambda do |name, seen|
      space = spaces[name]
      next [] if space.nil? || seen.include?(name)

      seen << name
      made = (space["defined_methods"] + space["generated_methods"]).reject { _1["singleton"] || _1["visibility"] == "private" }.map { _1["name"].to_sym }
      made + [space["superclass"], *space["includes"], *space["prepends"]].compact.flat_map { own.(_1.delete_prefix("::"), seen) }
    end
    found = spaces.select { |_, space| space["kind"] == "class" }.to_h { |name, _| [name, own.(name, Set.new).to_set] }
    facts["models"].each do |model|
      columns = (model["attributes"] + model["virtual_attributes"]).map { _1["name"] }
      held = found[model["name"]] ||= Set.new
      columns.each { |name| ["", "=", "?"].each { held << :"#{name}#{_1}" } }
      model["associations"].each { |each| ["", "="].each { held << :"#{each["name"]}#{_1}" } }
    end
    found
  end

  def uses
    found = Hash.new { |all, place| all[place] = [] }
    Dir.glob("{app,lib}/**/*.rb", base: @root).sort.each do |path|
      walk(Prism.parse(File.read(File.join(@root, path), encoding: "UTF-8")).value, [], nil, false, found)
    end
    found.default = nil
    found
  end

  def walk(node, scope, method, singleton, found)
    case node
    when Prism::ClassNode, Prism::ModuleNode
      scope += [node.constant_path.slice]
      method = nil
    when Prism::SingletonClassNode then singleton = true
    when Prism::DefNode then method = "#{"self." if singleton || node.receiver}#{node.name}"
    when Prism::CallNode
      owner = "::#{scope.join("::")}"
      case (receiver = node.receiver)
      when Prism::InstanceVariableReadNode then found[[owner, receiver.name.to_s]] << node.name
      when Prism::LocalVariableReadNode then found[[owner, method, receiver.name.to_s]] << node.name if method
      end
    end
    node.compact_child_nodes.each { walk(_1, scope, method, singleton, found) }
  end
end

if $PROGRAM_NAME == __FILE__
  abort "ruby evidence.rb <app> [<app> ...]" if ARGV.empty?

  plain = ->(type) { type.gsub(/ & ::[\w:]+::_Unsaved/, "").delete("()").split(" | ").uniq - ["nil"] }
  right = ->(given, type) { plain.(type) == [given] }
  puts %w[app guess derived right untyped].join("\t")
  ARGV.each do |root|
    evidence = OpportunityEvidence.new(root)
    kept = JSON.parse(File.read(File.join(root, ".sigfactory/results.json"), encoding: "UTF-8"))
    places = kept["variables"].reject { _1["owner"].include?("Sigfactory::Views") }.map { [_1["name"], [_1["owner"], _1["name"]], _1["type"]] } +
             kept["parameters"].map { [_1["parameter"], [_1["owner"], _1["method"], _1["parameter"]], _1["type"]] }
    received = []
    JSON.parse(File.read("#{root}.json")).fetch("files").each do |file|
      next unless file["kind"] == "ruby" && file["path"].match?(%r{\A(app|lib)/})

      lines = File.readlines(File.join(root, file["path"]), encoding: "UTF-8")
      (file["calls"] || []).each do |call|
        next unless %w[lvar ivar].include?(call.dig("receiver", "node"))

        name = lines[call["start"]["line"] - 1].byteslice(call["start"]["column"]..).to_s[/\A@?\w+/] or next
        type = call["receiver"]["type"].to_s
        received << [name, [file["path"], call["start"]["line"], name], %w[untyped self bot nil].include?(type) ? nil : type]
      end
    end
    rows = { "named" => places.filter_map { |name, place, type| (given = evidence.named(name, place)) && [place, given, type] },
             "used" => places.filter_map { |_, place, type| (given = evidence.used(place)) && [place, given, type] },
             "receivers named" => received.filter_map { |name, place, type| (given = evidence.named(name)) && [place, given, type] } }
    rows.each do |label, found|
      derived = found.select(&:last)
      wrong = derived.reject { |_, given, type| right.(given, type) }
      puts [File.basename(root), label, derived.size, derived.size - wrong.size, found.size - derived.size].join("\t")
      wrong.each { |place, given, type| warn "#{label} #{place.join(" ")}: guessed #{given}, derived #{type[0, 160]}" } if ENV["VERBOSE"]
    end
  end
end
