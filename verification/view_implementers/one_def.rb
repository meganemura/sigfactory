# frozen_string_literal: true

# The condition offered in place of the list of objects, as the harness
# reads it: a list stands where each member that the helper's text calls has
# one def in the app's texts and in what the booted app's views and helper
# tests answer.
require "json"
require "open3"
require "sigfactory/redefined"
require "sigfactory/closed_world"

module OneDef
  ANSWERS = <<~'R'
    require "./config/environment"
    require "json"
    require "rails/test_help"
    Rails.application.eager_load!
    asked = JSON.parse($stdin.read)
    holders = ObjectSpace.each_object(Class).select { !_1.singleton_class? && _1.respond_to?(:_helpers) }
    found = asked.to_h do |name|
      owners = holders.filter_map do |klass|
        next unless klass._helpers.method_defined?(name)
        owner = klass._helpers.instance_method(name).owner
        made = holders.any? { _1._helpers.equal?(owner) }
        next owner.name unless made
        # What helper_method writes calls the controller's own method.
        (klass.instance_method(name).owner.name if klass.method_defined?(name) || klass.private_method_defined?(name)) || "?"
      end
      owners += [ActionView::Base, ActionView::TestCase].filter_map { |k| k.instance_method(name).owner.name if k.method_defined?(name) || k.private_method_defined?(name) }
      [name, owners.uniq]
    end
    puts "ANSWERS #{JSON.dump(found)}"
  R

  def self.texts = Dir["{app,lib,test,spec,config}/**/*.rb"].to_h { [_1, File.read(_1)] }

  # name => the owner of its one def, for the names that have one.
  def self.sources(names)
    definitions = Sigfactory::Redefined.definitions(texts)
    out, = Bundler.with_unbundled_env { Open3.capture2e({ "BUNDLE_GEMFILE" => "#{Dir.pwd}/Gemfile", "RAILS_ENV" => "test" }, "bundle", "exec", "ruby", "-e", ANSWERS, stdin_data: JSON.dump(names)) }
    answers = JSON.parse(out[/^ANSWERS (.*)/, 1] || raise("the app did not answer: #{out.lines.first(3).join}"))
    names.filter_map do |name|
      given = definitions.select { Sigfactory::ClosedWorld.gives?(_1, name) }
      next unless given.size == 1 && given.first.owners&.size == 1 && !given.first.singleton
      owner = given.first.owners.first
      [name, owner] if answers.fetch(name) == [owner]
    end.to_h
  end

  def self.mark!
    paths = Dir["sig/sigfactory/**/*.rbs"].select { File.read(_1).include?("LISTED") }
    return if paths.empty?
    calls = paths.to_h do |path|
      text = File.read(path)
      name = text[/^interface (::[\w:]+)::_View/, 1]
      members = text[/^interface .*?^end/m].scan(/^  def ([^:\s]+):/).flatten
      ruby = texts.values.grep(/module #{name.split("::").last}\b/).join("\n")
      [path, [name, members.select { ruby.match?(/(?<![\w:@.])#{Regexp.escape(_1)}(?![\w?!:])/) }]]
    end
    sources = sources(calls.values.flat_map(&:last).uniq)
    calls.each do |path, (_, called)|
      # Only what the helper's text calls: a member that nothing calls keeps
      # a rename of its method from being written.
      text = File.read(path).sub(/^interface .*?^end/m) { |body| body.lines.select { |line| line !~ /^  def ([^:\s]+):/ || called.include?($1) }.join }
      text = text.sub("%a{implemented_by: LISTED}\n", "") unless called.all? { sources.key?(_1) }
      File.write(path, text)
    end
    # A view's copy of a controller's method says which method it runs.
    views = "sig/sigfactory/_views.rbs"
    File.write(views, File.read(views).gsub(/^  def ([^:\s]+):/) { sources[$1] ? "  %a{forwards_to: ::#{sources[$1]}##{$1}}\n#{$&}" : $& })
    Dir["sig/sigfactory/**/helper_methods.rbs"].each do |path|
      head, *rest = File.read(path).split(/^(?=interface )/)
      File.write(path, [head.gsub(/^  def ([^:\s]+):/) { sources[$1] ? "  %a{forwards_to: ::#{sources[$1]}##{$1}}\n#{$&}" : $& }, *rest].join)
    end
  end
end
