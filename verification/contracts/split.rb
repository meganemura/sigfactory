# frozen_string_literal: true

require "tmpdir"
require_relative "../dependencies/contract_files"
require_relative "../../lib/sigfactory/contracts"

module ContractSplit
  def self.run(root)
    lib = File.join(root, "lib/sigfactory/contracts")
    lock = File.join(root, "verification/metrics/premises.lock")
    [lib, lock].each { |dir| raise "destination exists: #{dir}" if File.exist?(dir) }
    source = File.read("#{lib}.json")
    contracts = ContractFiles.contracts(source)
    reviewed = ContractFiles.read_reviews("#{lock}.json")
    reviews = ContractFiles.reviews(reviewed)
    # Validate both sets before either becomes visible to a reader.
    Dir.mktmpdir("contract-split-", root) do |stage|
      staged_lib = File.join(stage, "contracts")
      staged_lock = File.join(stage, "premises.lock")
      ContractFiles.write(staged_lib, contracts)
      ContractFiles.write(staged_lock, reviews)
      gem = Sigfactory::Contracts
      raise "contract round trip failed" unless gem.dump(gem.decode(gem.rows(staged_lib))) == source
      raise "review round trip failed" unless ContractFiles.read_reviews(staged_lock) == reviewed

      File.rename(staged_lock, lock)
      File.rename(staged_lib, lib)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: ruby verification/contracts/split.rb" unless ARGV.empty?
  ContractSplit.run(File.expand_path("../..", __dir__))
end
