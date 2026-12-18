# docx_build_ins.html -> .docx via local Word COM; same pipeline as gen_bank_req_docx.ps1.
#  - heading styles -> Heiti black; header/footer; TOC field; core properties
#  - 2026-12: NO screenshots anymore (spec now ships online-prototype links as text);
#    the old package-level media swap stage (shots_ins) has been removed.
#  - 2026-12-14: step markers (STEP|n) added to diagnose COM stalls; SaveAs2 to an
#    ASCII temp name first, then rename (rules out CJK path issues in SaveAs).
# NOTE: keep this file ASCII-only (PowerShell 5.1 reads no-BOM ps1 as ANSI).
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$src  = Join-Path $root 'docx_build_ins.html'
# Huarun Baoxian - Shuju Yingyong Xuqiu Wendang.docx
$fname = [string]([char]0x534E) + [char]0x6DA6 + [char]0x4FDD + [char]0x9669 + '-' + [char]0x6570 + [char]0x636E + [char]0x5E94 + [char]0x7528 + [char]0x9700 + [char]0x6C42 + [char]0x6587 + [char]0x6863 + '.docx'
$dst  = Join-Path $root $fname
$tmp  = Join-Path $root '_out_ins.docx'
if (-not (Test-Path $src)) { throw "missing $src" }
function STEP($n){ Write-Output ("STEP|" + $n + "|" + (Get-Date -Format 'HH:mm:ss')) }

# "Huarun Baoxian molkuai . Shuju Yingyong Xuqiu Wendang"
$TITLE = [string]([char]0x534E) + [char]0x6DA6 + [char]0x4FDD + [char]0x9669 + [char]0x6A21 + [char]0x5757 + ' ' + [char]0x00B7 + ' ' + [char]0x6570 + [char]0x636E + [char]0x5E94 + [char]0x7528 + [char]0x9700 + [char]0x6C42 + [char]0x6587 + [char]0x6863
$HEI   = [string]([char]0x9ED1) + [char]0x4F53     # Heiti
$DI    = [string]([char]0x7B2C)                    # di
$YE    = [string]([char]0x9875)                    # ye
$GONG  = [string]([char]0x5171)                    # gong
$SUBJ  = [string]([char]0x9700) + [char]0x6C42 + [char]0x89C4 + [char]0x683C + [char]0x8BF4 + [char]0x660E + [char]0x4E66  # xq guige sming
$AUTH  = [string]([char]0x6218) + [char]0x7565 + [char]0x90E8                                      # zhanluebu

$word = New-Object -ComObject Word.Application
$word.Visible = $false
$word.DisplayAlerts = 0
# 2026-12-14: SaveAs 阶段空转修复——关闭拼写/语法即时检查、智能标记（SaveAs 时全文扫描，
# 大表格文档上是典型卡点）、后台字段更新；并卸载 COM 加载项。
$word.Options.CheckSpellingAsYouType = $false
$word.Options.CheckGrammarAsYouType = $false
try { $word.Options.UseSmartTags = $false } catch { Write-Output 'WARN: smart tags option n/a' }
try { $word.Options.UpdateFieldsBeforePrint = $false } catch {}
try { foreach ($ci in $word.COMAddIns) { try { $ci.Connect = $false } catch {} } } catch {}
STEP 'com-up'
try {
  $doc = $word.Documents.Open($src, $false, $false)   # writable: we modify
  STEP 'opened'
  $wd = $doc

  # ---- 1) built-in heading styles -> Heiti / black / formal sizes + outline levels ----
  foreach ($pair in @( @( -2, 16, 2 ), @( -3, 14, 3 ), @( -4, 13, 4 ), @( -5, 12, 5 ) )) {   # wdStyleHeading2..5
    $st = $wd.Styles.Item($pair[0])
    $st.Font.NameFarEast = $HEI
    $st.Font.Name = $HEI
    $st.Font.Bold = $true
    $st.Font.Color = 0
    $st.Font.Size = $pair[1]
    $st.ParagraphFormat.OutlineLevel = $pair[2]
  }
  STEP 'styles-done'

  # ---- 2) header / footer ----
  $sec = $wd.Sections.Item(1)
  $hdr = $sec.Headers.Item(1).Range            # wdHeaderFooterPrimary
  $hdr.Text = $TITLE
  $hdr.Font.Size = 9
  $hdr.ParagraphFormat.Alignment = 1           # center

  # footer: di {PAGE} ye  gong {NUMPAGES} ye
  $ftrP = $sec.Footers.Item(1)
  $fr = $ftrP.Range
  $fr.Text = "$DI "
  $fr = $ftrP.Range; $fr.Collapse(0)
  $null = $wd.Fields.Add($fr, 33, '', $true)          # wdFieldPage
  $fr = $ftrP.Range; $fr.Collapse(0); $fr.Text = " $YE  $GONG "
  $fr = $ftrP.Range; $fr.Collapse(0)
  $null = $wd.Fields.Add($fr, 26, '', $true)     # wdFieldNumPages
  $fr = $ftrP.Range; $fr.Collapse(0); $fr.Text = " $YE"
  $ftrP.Range.ParagraphFormat.Alignment = 1
  $ftrP.Range.Font.Size = 9
  STEP 'hdrftr-done'

  # ---- 2c) Normal style -> deliverable body text ----
  try {
    $nm = $wd.Styles.Item(-1)   # wdStyleNormal
    $nm.ParagraphFormat.Alignment = 3          # wdAlignParagraphJustify
    $nm.Font.Size = 10.5
  } catch { Write-Output 'WARN: Normal style tweak skipped' }

  # ---- 2b) layout normalization -> A4, 72pt margins ----
  $ps = $doc.PageSetup
  $ps.TopMargin = 72; $ps.BottomMargin = 72; $ps.LeftMargin = 72; $ps.RightMargin = 72
  $ps.HeaderDistance = 40; $ps.FooterDistance = 45
  try { $word.ActiveWindow.View.Type = 1 } catch { Write-Output 'WARN: view type not settable' }

  # tables: inline, fit-to-window 100%; dense tables drop to 9pt
  $nTab = 0; $nDense = 0
  foreach ($tbl in $doc.Tables) {
    try { $tbl.Rows.WrapAroundText = $false } catch {}
    try {
      $tbl.AutoFitBehavior(2)
      $tbl.PreferredWidthType = 2
      $tbl.PreferredWidth = 100
      if ($tbl.Columns.Count -gt 7) { $tbl.Range.Font.Size = 9; $nDense++ }
      $nTab++
    } catch { Write-Output ('WARN: table fit skipped: ' + $_.Exception.Message) }
  }
  Write-Output "TABLES_FITTED|$nTab|dense=$nDense"
  STEP 'tables-done'

  # screenshots: none anymore (prototype links only) - keep loop harmless for future
  $nImg = 0
  foreach ($sh in $doc.InlineShapes) {
    try {
      $sh.LockAspectRatio = -1
      if ($sh.Width -gt 440) { $sh.Width = 440 }
      $nImg++
    } catch { }
  }
  Write-Output "IMAGES_RESIZED|$nImg"

  # ---- 3) TOC field at placeholder ----
  $rng = $wd.Content
  $found = $rng.Find.Execute('__TOC_PLACEHOLDER__')
  $toc = $null
  if ($found) {
    $rng.Text = ''
    $toc = $wd.TablesOfContents.Add($rng, $true, 2, 4, $false)
    $toc.Update()
  } else {
    Write-Output 'WARN: TOC placeholder not found'
  }
  STEP 'toc-added'

  # ---- 4) core properties ----
  try {
    $props = $doc.BuiltInDocumentProperties
    $props.Item('Title').Value = $TITLE
    $props.Item('Subject').Value = $SUBJ
    $props.Item('Author').Value = $AUTH
  } catch { Write-Output ('WARN: doc properties skipped: ' + $_.Exception.Message) }
  STEP 'props-done'

  # ---- 5) refresh fields (TOC page nos + header/footer), then ONE save ----
  # NOTE (2026-12-14): with PAGE+NUMPAGES fields + a TOC, this 15-table doc needs a full
  # repagination that costs ~10-25min on this box (slow but PROGRESSING — CPU grows).
  # Keep it to a SINGLE SaveAs (was two -> doubled the cost). Do NOT kill while saving.
  $null = $wd.Repaginate
  $sec.Footers.Item(1).Range.Fields.Update() | Out-Null
  $sec.Headers.Item(1).Range.Fields.Update() | Out-Null
  if ($toc) { $toc.Update() }
  STEP 'refreshed'
  if (Test-Path $tmp) { Remove-Item $tmp -Force }
  $doc.SaveAs2($tmp, 12)   # 12 = wdFormatXMLDocument (.docx)
  STEP 'saved'
  $nTables = $doc.Tables.Count
  $nPages  = $doc.ComputeStatistics(2)  # wdStatisticPages
  $doc.Close($false)
  if (Test-Path $dst) { Remove-Item $dst -Force }
  Move-Item $tmp $dst -Force
  Write-Output "DOCX_SAVED|$dst|tables=$nTables|pages=$nPages"
} finally {
  $word.Quit()
  [System.Runtime.Interopservices.Marshal]::ReleaseComObject($word) | Out-Null
  STEP 'word-quit'
}

# ---- 6) reopen to verify the package opens cleanly ----
try {
  $word2 = New-Object -ComObject Word.Application
  $word2.Visible = $false
  $word2.DisplayAlerts = 0
  try {
    $doc2 = $word2.Documents.Open($dst, $false, $true)   # read-only
    $pages2 = $doc2.ComputeStatistics(2)
    $shapes2 = $doc2.InlineShapes.Count
    $doc2.Close($false)
    Write-Output "VERIFY_OK|pages=$pages2|inlineShapes=$shapes2"
  } finally {
    $word2.Quit()
    [System.Runtime.Interopservices.Marshal]::ReleaseComObject($word2) | Out-Null
  }
} catch {
  Write-Output ('WARN verify open failed: ' + $_.Exception.Message)
}
