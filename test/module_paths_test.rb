# frozen_string_literal: true

require "test_helper"
require "rbs"
require "hegel"
require "sigfactory/results"
require "sigfactory/receivers"

# Results.one_path? decides where a module's variable can be declared on
# the module (SIGFACTORY_MODULE_VARIABLES=1). RBS refuses the declaration
# where a class reaches the module along two paths, so the property test
# builds the hierarchy as RBS and asks RBS itself.
class ModulePathsTest < Minitest::Test
  include Hegel::Syntax::Methods

  R = Sigfactory::Results

  def hierarchy(parents: {}, modules: Set["Signed"], mixins: {}, open: Set.new, views: Set.new)
    Sigfactory::Receivers.hierarchy(parents:, modules:, mixins:, closed: parents.keys.to_set, open:, views:)
  end

  def test_classes_that_each_mix_the_module_in_once_hold_one_variable
    assert R.one_path?(hierarchy(parents: { "Parcel" => nil, "Crate" => nil }, mixins: { "Parcel" => ["Signed"], "Crate" => ["Signed"] }), "Signed")
    assert R.one_path?(hierarchy(parents: { "Parcel" => nil, "Letter" => "Parcel" }, mixins: { "Parcel" => ["Signed"] }), "Signed")
    # A module that extends itself is its own host, once, and another
    # module that extends itself adds no path.
    assert R.one_path?(hierarchy(mixins: { "Signed" => ["Signed"] }), "Signed")
    assert R.one_path?(hierarchy(parents: { "Parcel" => nil }, modules: Set["Signed", "Digest"], mixins: { "Parcel" => ["Signed"], "Digest" => ["Digest"] }), "Signed")
  end

  def test_a_second_path_is_refused
    # A subclass that mixes the module in again.
    refute R.one_path?(hierarchy(parents: { "Parcel" => nil, "Letter" => "Parcel" }, mixins: { "Parcel" => ["Signed"], "Letter" => ["Signed"] }), "Signed")
    # A module that mixes it in, beside the class's own.
    refute R.one_path?(hierarchy(parents: { "Parcel" => nil }, modules: Set["Signed", "Stamped"], mixins: { "Parcel" => %w[Signed Stamped], "Stamped" => ["Signed"] }), "Signed")
  end

  def test_a_host_outside_the_hierarchy_is_refused
    # A library class the booted app shows mixing it in (Workspace.patched).
    patched = hierarchy(parents: { "Parcel" => nil }, mixins: { "Parcel" => ["Signed"] })
    patched = patched.with(hosts: patched.hosts.merge("Signed" => [*patched.hosts.fetch("Signed"), "Library::Controller"]))
    refute R.one_path?(patched, "Signed")
    refute R.one_path?(hierarchy(parents: { "Parcel" => nil }, mixins: { "Parcel" => ["Signed"] }, open: Set["Signed"]), "Signed")
  end

  def test_a_module_a_view_mixes_in_keeps_one_host
    views = Set["Views::Parcels", "Views::Crates"]
    assert R.one_path?(hierarchy(mixins: { "Views::Parcels" => ["Signed"] }, views:), "Signed")
    refute R.one_path?(hierarchy(mixins: { "Views::Parcels" => ["Signed"], "Views::Crates" => ["Signed"] }, views:), "Signed")
  end

  CLASSES = %w[Parcel Letter Crate Box].freeze
  MODULES = %w[Signed Stamped Sealed].freeze

  # Wherever one_path? holds, RBS builds every class and module of the
  # hierarchy, instance and singleton, with the variable Signed declares.
  def test_rbs_holds_the_variable_wherever_one_path_says_so
    Hegel.test(test_cases: 80, seed: 307) do |tc|
      parents = {} #: Hash[String, String?]
      CLASSES.each_with_index { |name, index| parents[name] = index.zero? ? nil : tc.draw(sampled_from([nil, *CLASSES.take(index)])) }
      mixins = {} #: Hash[String, Array[String]]
      kinds = {} #: Hash[[String, String], Symbol]
      [*CLASSES, *MODULES].each do |name|
        # A module mixes in only modules after it, so there is no cycle,
        # as Ruby refuses one.
        # A module may extend itself.
        choices = CLASSES.include?(name) ? MODULES : [name, *MODULES.drop(MODULES.index(name).to_i + 1)]
        picked = choices.select { tc.draw(booleans) }
        picked.each { kinds[[name, _1]] = _1 == name ? :extend : tc.draw(sampled_from(%i[include extend prepend])) }
        mixins[name] = picked
      end
      found = R.one_path?(hierarchy(parents:, modules: MODULES.to_set, mixins:), "Signed")
      next unless found

      rbs = [*CLASSES.map { |name| "class #{name}#{" < #{parents[name]}" if parents[name]}\n#{mixins[name].map { "  #{kinds[[name, _1]]} #{_1}" }.join("\n")}\nend" },
             *MODULES.map { |name| "module #{name}\n#{"  @seal: String\n" if name == "Signed"}#{mixins[name].map { "  #{kinds[[name, _1]]} #{_1}" }.join("\n")}\nend" }].join("\n")
      assert_nil rbs_error(rbs), rbs
    end
  end

  # @rbs source: String
  def rbs_error(source)
    env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new)
    buffer = RBS::Buffer.new(name: "hierarchy.rbs", content: source)
    _, directives, declarations = RBS::Parser.parse_signature(buffer)
    env.add_source(RBS::Source::RBS.new(buffer, directives, declarations))
    builder = RBS::DefinitionBuilder.new(env: env.resolve_type_names)
    [*CLASSES, *MODULES].each do |name|
      type = RBS::TypeName.parse("::#{name}")
      builder.build_instance(type)
      builder.build_singleton(type)
    end
    nil
  rescue RBS::InstanceVariableDuplicationError => e
    e.message
  end
end
