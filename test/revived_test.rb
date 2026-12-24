# frozen_string_literal: true

require_relative "test_helper"

# A loader that revives an object from data sets its instance variables to
# what the data holds, with no write the checker sees, so a text that may
# revive one counts as a write of any variable (Outline.variable_sets).
class RevivedTest < Minitest::Test
  def any?(text, owned = Set[nil]) = Sigfactory::Outline.variable_sets(text, owned:).any? { _1[0].nil? }

  def test_a_loader_that_may_revive_an_object_writes_any_variable
    ['YAML.unsafe_load(text)', 'Psych.safe_load(text, permitted_classes: [Q])',
     'YAML.load(text, permitted_classes: classes)', 'Marshal.load(bytes)', "::Marshal.load(bytes)", 'Marshal.load(Marshal.dump(value))', 'Marshal.send(:dump, value)',
     'Oj.load(text)',
     'serialize :data, coder: YAML', 'coder = Psych', 'YAML.send(name, text)', 'Object.const_get("Marshal")',
     "class Q; def init_with(coder) = nil; end", "class Q; def marshal_load(data) = nil; end",
     "class Q; def self.json_create(data) = new; end", "YAML.unsafe_load_file(path)", "YAML.load_stream(file)", "YAML.parse(text).to_ruby",
     "YAML.safe_load(text, [Q])", "YAML.safe_load(text, **options)", "YAML.safe_load(*all)", 'YAML.safe_load(text, permitted_classes: ["Q"])', "options = { permitted_classes: list }",
     "serialize :box, yaml: { unsafe_load: true }", "serialize :box, yaml: { permitted_classes: [Q] }", "config.active_record.use_yaml_unsafe_load = true",
     "config.active_record.use_yaml_unsafe_load ||= on", "config.active_record.update(use_yaml_unsafe_load: true)", "ActiveRecord.public_send(:use_yaml_unsafe_load=, true)",
     "config.active_record.yaml_column_permitted_classes = [Q]", "config.active_record.yaml_column_permitted_classes += [Date, Q]",
     "config.active_record.yaml_column_permitted_classes << Q", "ActiveRecord.yaml_column_permitted_classes = list"].each do |text|
      assert any?(text, Set["Q"]), text
    end
  end

  # A record keeps its state in variables, which a text can fill so with no
  # word of them (Workspace::RECORD_BUILDER).
  def test_the_first_line_that_fills_variables_with_no_name_is_found
    line = ->(text) { Sigfactory::Loaders.unnamed(Prism.parse(text).value, Set["Q"]) }
    ["\nMarshal.load(bytes)", "\nYAML.unsafe_load(text)", "\nitem.instance_variable_set(name, nil)", "\nitem.instance_variable_set(*pair)",
     "\nitem.send(:instance_variable_set, :@x, 1)", "\nitem.method(:instance_variable_set)"].each { assert_equal 2, line.(_1), _1 }
    ["", "YAML.load_file(path)", "Marshal.dump(item)", "item.instance_variable_set(:@x, 1)", "item.instance_variable_get(name)"].each { assert_nil line.(_1), _1 }
  end

  # A class the app does not define holds no variable of the app's. One that
  # the app may define under a name it does not spell can be any.
  def test_a_loader_told_to_build_classes_outside_the_app_writes_nothing
    ["YAML.safe_load(text, permitted_classes: [Date, ::Symbol])", "YAML.safe_load_file(path, aliases: true, permitted_classes: [])", "Psych.safe_load_stream(text) { |it| it }",
     "config.active_record.use_yaml_unsafe_load = false", "config.active_record.yaml_column_permitted_classes = [ActiveSupport::HashWithIndifferentAccess]",
     "config.active_record.yaml_column_permitted_classes += [Date]", "serialize :data, yaml: { permitted_classes: [Date], unsafe_load: false }"].each do |text|
      refute any?(text, Set["Q"]), text
    end
    assert any?("YAML.safe_load(text, permitted_classes: [Date])", Set["Q", nil])
    assert any?("YAML.safe_load(text, permitted_classes: [Date])", Set["Date"])
    owned = ->(text) { Sigfactory::Loaders.owned(Prism.parse(text).value) }
    assert_equal Set["Q", "M", "Kid", "Low", "Mid", "Top"], owned.("class M::Q; end; module M; end; Kid = Q; M::Low ||= Q; Mid, x = Q, 1; Object.const_set(:Top, Q)")
    assert_equal Set[nil], owned.("Object.const_set(name, Q)")
    assert_equal Set[nil], owned.("Object.send(:const_set, name, Q)")
  end

  # Rails builds the object a tag names when it reads a configuration file.
  def test_a_tag_in_a_yaml_file_that_names_a_class_writes_any_variable
    all = ->(path, text) { Sigfactory::Workspace.variable_sets({ path => text })[1] }
    assert_equal "config/box.yml:2", all.("config/box.yml", "shared:\n  box: !ruby/object:Box {}\n")
    assert_equal "config/box.yaml:1", all.("config/box.yaml", "box: !<tag:ruby.yaml.org,2002:object:Box> {}\n")
    assert_nil all.("config/box.yml", "box: !ruby/symbol a\n")
  end

  # JSON revives only a class that defines json_create, which counts above.
  def test_a_load_of_plain_data_writes_nothing
    ['YAML.load(text)', 'YAML.safe_load(text)',
     'Psych.safe_load(text, aliases: true)', 'JSON.parse(text, symbolize_names: true)', 'YAML.dump(value)', 'Marshal.dump(value)', '::Marshal.dump(value)',
     'JSON.generate(value)', 'YAML.load_file(path)', 'JSON.parse(text, create_additions: true)', 'JSON.load(text)',
     'store :settings, coder: JSON'].each do |text|
      refute any?(text), text
    end
  end
end
