param(
 [Parameter(Mandatory=$true)][string]$PayloadPath,
 [Parameter(Mandatory=$true)][string]$Version,
 [Parameter(Mandatory=$true)][string]$OutFile,
 [string]$ExtensionPath,[string]$ExpectedExecutable,[string]$CoreRoot,[string]$Go='go',
 [switch]$TestUI
)
$ErrorActionPreference='Stop'
if([IO.Path]::GetFileName($OutFile) -ne "Screencast-$Version-Release-x64.exe"){throw 'Installer filename must include the product version'}
$repo=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if(!$CoreRoot){
 $localCore=Join-Path $repo 'installer-core'
 if(Test-Path (Join-Path $localCore 'build.ps1')){$CoreRoot=$localCore}
 else{
  $pin=Get-Content (Join-Path $repo 'installer-core.json') -Raw | ConvertFrom-Json
  if($pin.repository -ne 'sanderstripa/connect' -or $pin.commit -notmatch '^[a-f0-9]{40}$'){throw 'Invalid shared installer pin'}
  $checkout=Join-Path $repo '.connect-installer-source'
  if(!(Test-Path (Join-Path $checkout '.git'))){
   git init $checkout
   if($LASTEXITCODE){throw 'Core checkout initialization failed'}
   git -C $checkout remote add origin "https://github.com/$($pin.repository).git"
   if($LASTEXITCODE){throw 'Core remote setup failed'}
  }
  $current=git -C $checkout rev-parse HEAD 2>$null
  if($current -ne $pin.commit){
   if(git -C $checkout status --porcelain --untracked-files=no){throw 'Shared core has local source changes'}
   git -C $checkout fetch --depth 1 origin $pin.commit
   if($LASTEXITCODE){throw 'Pinned installer core fetch failed'}
   git -C $checkout checkout --detach $pin.commit
   if($LASTEXITCODE){throw 'Pinned installer core checkout failed'}
  }
  if((git -C $checkout rev-parse HEAD) -ne $pin.commit){throw 'Installer core revision mismatch'}
  $CoreRoot=Join-Path $checkout 'installer-core'
 }
}
$core=(Resolve-Path -LiteralPath $CoreRoot).Path
& (Join-Path $PSScriptRoot 'patch-installer-branding.ps1') -CoreRoot $core -Version $Version
$sourceCommit=(git -C $repo rev-parse HEAD).Trim()
# Apply only product-local presentation, restoring the pinned core after building/review.
$stylePath=Join-Path $core 'core/web/style.css'
$styleBytes=[IO.File]::ReadAllBytes($stylePath)
$theme=[IO.File]::ReadAllText((Join-Path $repo 'installer/soulu-theme.css'))
try{
 [IO.File]::WriteAllText($stylePath,[Text.Encoding]::UTF8.GetString($styleBytes)+"`n"+$theme,[Text.UTF8Encoding]::new($false))
& (Join-Path $core 'build.ps1') -Product 'screencast' -PayloadPath $PayloadPath -Version $Version -OutFile $OutFile -ExtensionPath $ExtensionPath -ExpectedExecutable $ExpectedExecutable -ProductCommit $sourceCommit -Go $Go
if($LASTEXITCODE){throw 'Shared installer build failed'}
if($TestUI){
  # The approved first screen has no eyebrow. Click the visible title to test dismissal instead.
  $reviewPath=Join-Path $core 'ui-review.cjs'
  $reviewBytes=[IO.File]::ReadAllBytes($reviewPath)
  try {
   $reviewText=[Text.Encoding]::UTF8.GetString($reviewBytes)
   $oldClick="page.locator('#languageEyebrow').click()"
   $oldGeometry='    const geometry='
   if(!$reviewText.Contains($oldClick) -or !$reviewText.Contains($oldGeometry)){throw 'Installer UI review contract changed'}
   $reviewText=$reviewText.Replace($oldClick,"page.locator('#languageStep h1').click()")
   $designCheck=@'
    if(id==='screencast'){assert.equal(await page.evaluate(()=>getComputedStyle(document.body).backgroundColor),theme==='light'?'rgb(252, 250, 253)':'rgb(8, 9, 11)');assert.equal(await page.locator('#languageEyebrow').isVisible(),false);assert.equal((await page.locator('#languageStep .ribbon').boundingBox()).width,860);assert.equal(await page.locator('footer').evaluate(e=>getComputedStyle(e).borderTopWidth),'1px')}
'@
   $reviewText=$reviewText.Replace($oldGeometry,$designCheck+"`n"+$oldGeometry)
   [IO.File]::WriteAllText($reviewPath,$reviewText,[Text.UTF8Encoding]::new($false))
   & (Join-Path $core 'test-ui.ps1') -OutputDirectory (Join-Path $repo '.tmp/installer-review')
  } finally { [IO.File]::WriteAllBytes($reviewPath,$reviewBytes) }
 }
}finally{
 [IO.File]::WriteAllBytes($stylePath,$styleBytes)
}
