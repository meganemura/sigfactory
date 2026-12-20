# frozen_string_literal: true

require "json"
require "digest"

# Observe the *caller site*, not any join a helper happens to execute.
# Run via rails runner in the disposable CodeTriage test app.
module JoinProbe
  module_function

  def observe(path, line, receiver, &call)
    owner = receiver == File ? File.singleton_class : Array
    events = []
    watcher = TracePoint.new(:call, :c_call, :c_return) do |tp|
      next unless tp.method_id == :join && tp.lineno == line && File.expand_path(tp.path) == path

      native = tp.defined_class.equal?(owner) && tp.callee_id == :join &&
               (receiver == File ? tp.self.equal?(File) : tp.self.instance_of?(Array))
      events << (native ? tp.event.to_s : "other")
    end
    begin
      value = watcher.enable(&call)
    rescue NameError => e
      return { "events" => events, "missing" => e.name.to_s }
    end
    { "events" => events, "string" => value.is_a?(String) }
  end

  def run(root)
    raise "test app required" unless Rails.env.test?
    require "docs_doctor/loader"
    location = ->(path) { File.join(root, path) }
    loader = DocsDoctor::Loader.allocate
    loader.lang = "ruby"
    loader.name = "rdoc"
    repo = Repo.new
    url = GithubUrlFromBasePathLine.new("base", "sha", "file", 4)
    {
      "GithubUrlFromBasePathLine#to_github" =>
        observe(location.call("app/models/github_url_from_base_path_line.rb"), 13, File) { url.to_github },
      "Repo#repo_path" => observe(location.call("app/models/repo.rb"), 217, File) { repo.repo_path },
      "DocsDoctor::Loader#path" => observe(location.call("lib/docs_doctor/loader.rb"), 25, Array) { loader.path }
    }
  end
end

if ENV["SIGFACTORY_JOIN_PROBE"]
  rows = JoinProbe.run(Rails.root.to_s)
  input = File.binread(ENV.fetch("SIGFACTORY_JOIN_TRACE"))
  result = { "trace_sha256" => Digest::SHA256.hexdigest(input), "sites" => rows }
  File.open(ENV.fetch("SIGFACTORY_JOIN_PROBE"), "wx") { |f| f.puts JSON.pretty_generate(result) }
end
