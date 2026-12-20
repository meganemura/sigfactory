# frozen_string_literal: true

require_relative "finding_observer"
require_relative "finding_candidates"
require_relative "check_finding"

module MissingArgumentProbe
  module_function

  def probe(site)
    owner, method = site.fetch("key").split("#")
    klass = Object.const_get(owner, false)
    return unless klass.is_a?(Class) && klass < ActiveRecord::Base && !klass.abstract_class?
    path = Rails.root.join(site.fetch("file")).to_s
    arg = site.fetch("arg")
    repo = klass.new
    target = repo.public_method(method)
    return unless target.owner == klass && target.source_location == [path, site.fetch("definition")]
    facts = snapshot(repo, arg)
    return { skipped: facts } if CheckFinding.lookup(JSON.parse(JSON.generate(lookup: facts))).any?
    observed = observe(repo, path, method, site.fetch("join"), facts)
    repo.define_singleton_method(arg) { "sample" }
    { site: site, ruby: RUBY_VERSION, rails: Rails.version, digest: site.fetch("digest"),
      observed: observed, control: observe(repo, path, method, site.fetch("join"), snapshot(repo, arg)) }
  end

  def run
    raise "test app required" unless Rails.env.test?
    sites = FindingCandidates.scan(Rails.root)
    unless ENV["SIGFACTORY_SCAN"] == "1"
      site = sites.find { _1["key"] == "Repo#repo_path" && _1["digest"] == CheckFinding::PIN }
      result = probe(site)
      raise "expected unresolved path" unless result&.key?(:observed)
      return result
    end
    sites.map do |site|
      evidence = probe(site)
      if evidence&.key?(:skipped)
        { site: site, lookup: evidence.fetch(:skipped) }
      else
        { site: site, evidence: evidence }
      end
    rescue StandardError => e
      { site: site, error: e.class.name }
    end
  end
end

File.open(ENV.fetch("SIGFACTORY_FINDING"), "wx") { |f| f.puts JSON.pretty_generate(MissingArgumentProbe.run) }
