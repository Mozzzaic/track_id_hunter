Rails.application.routes.draw do
  root 'pages#home'
  post 'upload', to: 'pages#upload'
end
