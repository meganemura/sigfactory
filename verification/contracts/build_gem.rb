# frozen_string_literal: true

# Build from a private staging directory. Never place a packed copy next
# to the editable files in the checkout.
require "fileutils"
require "rubygems/package"
require "tmpdir"
require_relative "../../lib/sigfactory/contracts"

module ContractGem
  DIRECTORY = "lib/sigfactory/contracts"

  def self.build(spec, root)
    output = File.join(root, spec.file_name)
    contracts = Sigfactory::Contracts
    rows = contracts.rows(File.join(root, DIRECTORY))
    packed = contracts.dump(contracts.decode(rows))
    raise "packing changed the contract rows" unless contracts.parse(packed) == rows

    Dir.mktmpdir do |stage|
      files = spec.files.reject { _1.start_with?("#{DIRECTORY}/") }
      files.each do |file|
        target = File.join(stage, file)
        FileUtils.mkdir_p(File.dirname(target))
        FileUtils.cp(File.join(root, file), target, preserve: true)
      end
      FileUtils.mkdir_p(File.join(stage, "lib/sigfactory"))
      File.binwrite(File.join(stage, "#{DIRECTORY}.json"), packed)
      spec.files = files | ["#{DIRECTORY}.json"]
      Dir.chdir(stage) { Gem::Package.build(spec, false, false, output) }
    end
    output
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: ruby verification/contracts/build_gem.rb" unless ARGV.empty?
  Dir.chdir(File.expand_path("../..", __dir__)) do
    spec = Gem::Specification.load("sigfactory.gemspec") or abort "cannot load sigfactory.gemspec"
    ContractGem.build(spec, Dir.pwd)
  end
end
