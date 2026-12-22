# frozen_string_literal: true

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
    ContractFiles.write(lib, contracts)
    ContractFiles.write(lock, reviews)
    gem = Sigfactory::Contracts
    raise "contract round trip failed" unless gem.dump(gem.decode(gem.rows(lib))) == source
    raise "review round trip failed" unless ContractFiles.read_reviews(lock) == reviewed
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: ruby verification/contracts/split.rb" unless ARGV.empty?
  ContractSplit.run(File.expand_path("../..", __dir__))
end
