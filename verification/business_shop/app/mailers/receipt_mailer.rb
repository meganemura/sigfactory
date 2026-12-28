# frozen_string_literal: true

class ReceiptMailer < ActionMailer::Base
  before_action :load_customer

  def receipt
    mail(to: @customer.emal, body: "Paid") # bug: emal - recipient email
  end

  private

  def load_customer
    @customer = Customer.find_by(id: params[:id])
    raise ActiveRecord::RecordNotFound unless @customer
  end
end
