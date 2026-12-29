class User < ApplicationRecord
  has_many :consultations

  devise :database_authenticatable, :registerable, :validatable
end
