# frozen_string_literal: true

# Run with rails runner in a disposable CodeTriage test app.
require "json"
require "digest"

module MissingArgumentProbe
  module_function

  def observe(repo, path)
    Repo.define_attribute_methods
    defined_method = repo.singleton_class.ancestors.any? do |owner|
      [owner.public_instance_methods(false), owner.protected_instance_methods(false),
       owner.private_instance_methods(false)].any? { _1.include?(:path) }
    end
    facts = {
      defined: defined_method, generated: Repo.attribute_names.include?("path"),
      matched: !!repo.send(:matched_attribute_method, "path"), responds: repo.respond_to?(:path, true)
    }
    handler = repo.method(:method_missing)
    facts[:handlers] = []
    while handler
      facts[:handlers] << handler.owner.to_s
      handler = handler.super_method
    end
    facts[:file] = Repo.const_get(:File).equal?(File)
    events = []
    observer = TracePoint.new(:call, :c_call) do |tp|
      if tp.self.equal?(repo) && tp.method_id == :method_missing
        events << [tp.event, tp.defined_class.to_s]
      elsif tp.method_id == :join && File.expand_path(tp.path) == path && tp.lineno == 217
        events << [tp.event, "join"]
      end
    end
    begin
      result = observer.enable { repo.repo_path }
      outcome = { returned: result }
    rescue NameError => e
      frame = e.backtrace_locations.find { |loc| loc.absolute_path == path }
      outcome = { exception: e.class.name, name: e.name, receiver: e.receiver.equal?(repo), line: frame&.lineno }
    end
    { lookup: facts, events: events, outcome: outcome }
  end

  def run
    raise "test app required" unless Rails.env.test?
    path = Rails.root.join("app/models/repo.rb").to_s
    raise "unexpected target" unless Repo.instance_method(:repo_path).source_location == [path, 216]
    repo = Repo.new
    observed = observe(repo, path)
    repo.define_singleton_method(:path) { "sample" }
    { ruby: RUBY_VERSION, rails: Rails.version, digest: Digest::SHA256.file(path).hexdigest,
      observed: observed, control: observe(repo, path) }
  end
end

File.open(ENV.fetch("SIGFACTORY_FINDING"), "wx") { |f| f.puts JSON.pretty_generate(MissingArgumentProbe.run) }
