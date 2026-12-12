# SecretSanta

## Publicar a versão Web no Firebase Hosting

O Hosting publica o build do Flutter (`build/web`) e mantém as páginas de
política de privacidade, exclusão de conta, instalação e verificação Android
`/.well-known/assetlinks.json`. As rotas do `go_router`, incluindo `/event/:id`,
retornam ao app Flutter; com o aplicativo Android instalado, os App Links
continuam sendo verificados pelo `assetlinks.json`.

1. Confirme no Firebase Console que o projeto `galdinos-secret-santa` tem um
   app Web registrado e que Google está habilitado em Authentication.
2. Em Authentication > Settings, confira os domínios autorizados
   `galdinos-secret-santa.web.app` e `galdinos-secret-santa.firebaseapp.com`.
   Adicione também o domínio próprio, se houver. Para domínio próprio, confirme
   no provedor OAuth do Google as origens JavaScript e o callback Firebase
   `https://<auth-domain>/__/auth/handler`.
3. Na raiz do projeto, gere o build e copie as páginas estáticas para a saída:

   ```powershell
   node scripts/build_web.cjs
   ```

4. Opcionalmente, valide a saída local com o emulador do Hosting:

   ```powershell
   firebase emulators:start --only hosting --project galdinos-secret-santa
   ```

   Acesse `http://127.0.0.1:5000` e confira a página inicial, as rotas
   `/event/<id>` e as páginas estáticas.
5. Publique somente o Hosting:

   ```powershell
   firebase deploy --only hosting --project galdinos-secret-santa
   ```

O script não copia `public/index.html`: essa página era o fallback antigo de
links Android; agora `/event/:id` é atendido pela rota de convite do app Web.
Os arquivos estáticos são copiados após cada build sem substituir o `index.html`
gerado pelo Flutter. Depois da publicação, teste login Google, acesso direto e
reload de `/event/<id>`, além de `/privacy-policy.html`,
`/account-deletion.html`, `/install.html` e
`/.well-known/assetlinks.json`.

Push notifications continuam Android-only. No Web, realizar o sorteio e revelar
o participante permanecem desabilitados até haver uma forma de reautenticação
compatível com navegador. A implantação das Cloud Functions é independente e
não é necessária para publicar o Hosting.
