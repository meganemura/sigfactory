# frozen_string_literal: true

require "tmpdir"
require_relative "mixin_observation"

Dir.mktmpdir do |root|
  Dir.mkdir("#{root}/app")
  source = "module M; end; class Host; include M; extend M; target.prepend M; end"
  File.write("#{root}/app/host.rb", source)
  files = { "app/host.rb" => Digest::SHA256.hexdigest(source) }
  rows = []
  facts = { "inputs" => { "files" => files }, "patches" => rows }
  raise unless MixinObservation.audit(root, facts).last == { no_owner: 2, indirect: 1 }

  rows << { "name" => "Host", "includes" => ["M"], "extends" => [] }
  raise unless MixinObservation.audit(root, facts).last == { name_seen: 1, not_listed: 1, indirect: 1 }

  ["unmatched source", "inventory changed"].each do |reason|
    if reason == "unmatched source"
      File.write("#{root}/app/host.rb", source + " ")
    else
      File.write("#{root}/app/host.rb", source)
      files["app/missing.rb"] = "absent"
    end
    begin
      MixinObservation.audit(root, facts)
      raise "unexpected acceptance"
    rescue RuntimeError => e
      raise unless e.message == reason
    end
  end
end
puts "Four snapshot controls passed"
