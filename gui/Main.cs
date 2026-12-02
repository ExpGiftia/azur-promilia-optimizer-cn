using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyVersion("1.1.1.0")]
[assembly: AssemblyInformationalVersion("1.1.1-beta.1")]
internal partial class Optimizer : Form
{
    const string VersionLabel = "v1.1.1-beta.1";
#if CN
    static readonly bool Mainland = true;
#else
    static readonly bool Mainland = false;
#endif
#if JA
    const string Language = "ja";
#elif TW
    const string Language = "zh-TW";
#elif ZH
    const string Language = "zh-CN";
#else
    const string Language = "en";
#endif
    readonly Dictionary<string,string> words = new Dictionary<string,string>();
    readonly ComboBox themes = Combo(), scope = Combo(), clients = Combo();
    readonly ListBox groups = new ListBox(), actions = new ListBox();
    readonly Label hint = new Label(), state = new Label();
    readonly NumericUpDown minutes = new NumericUpDown();
    readonly FlowLayoutPanel duration = Row();
    readonly Panel body = new Panel();
    Button run, refresh, browse, release, details;
    bool busy, checking;
    Color paper, ink, field;
    readonly Color blue = Color.FromArgb(35, 100, 193);
    string log = "";
    string Scope { get { return Mainland ? (scope.SelectedIndex == 1 ? "All" : "CN") : "EN"; } }
    string ActionId { get { var item = actions.SelectedItem as Item; return item == null ? "" : item.Key; } }
    string T(string key) { return words[key]; }
    sealed class Item {
        public string Key, Text, Folder; public bool Manual;
        public override string ToString() { return Text; }
    }

    [STAThread] static void Main() {
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        Application.Run(new Optimizer());
    }
    static ComboBox Combo() { return new ComboBox { DropDownStyle=ComboBoxStyle.DropDownList, FlatStyle=FlatStyle.Flat }; }
    static FlowLayoutPanel Row() { return new FlowLayoutPanel {AutoSize=true,WrapContents=false,Dock=DockStyle.Fill}; }
    Button Btn(string key, Action click) {
        var b = new Button { Text=T(key), AutoSize=true, FlatStyle=FlatStyle.Flat, Padding=new Padding(8,3,8,3), Cursor=Cursors.Hand };
        b.FlatAppearance.BorderSize=0; b.Click += delegate { click(); }; return b;
    }
    Label Caption(string value,int size) {
        return new Label {Text=value, AutoSize=true, Font=new Font(Font.FontFamily,size,FontStyle.Bold), Margin=new Padding(2,9,4,5)};
    }
    static TableLayoutPanel Stack() { return new TableLayoutPanel {Dock=DockStyle.Fill,ColumnCount=1,AutoSize=false}; }
    public Optimizer() {
        using(var reader = new StreamReader(Assembly.GetExecutingAssembly().GetManifestResourceStream("Strings"))) {
            int col = Array.IndexOf(new[]{"en","ja","zh-TW","zh-CN"},Language)+1;
            string line; while((line=reader.ReadLine())!=null) {var parts=line.Split('\t'); if(parts.Length!=5) throw new InvalidDataException(line); words.Add(parts[0],parts[col]);}
        }
        Text=T("title")+"  "+VersionLabel; Font=new Font("Segoe UI",10);
        AutoScaleMode=AutoScaleMode.Dpi; StartPosition=FormStartPosition.CenterScreen;
        ClientSize=new Size(890,585); MinimumSize=new Size(810,560);
        SizeChanged+=delegate{if(IsHandleCreated)Chrome(this);};
        var root=Stack(); root.Padding=new Padding(22,12,22,14); Controls.Add(root);
        root.RowCount=5;
        foreach(var h in new[]{52,91,-1,64,46}) root.RowStyles.Add(h<0?new RowStyle(SizeType.Percent,100):new RowStyle(SizeType.Absolute,h));
        var head = new TableLayoutPanel {Dock=DockStyle.Fill,ColumnCount=2};
        head.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,100)); head.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        head.Controls.Add(Caption(T("title"),17),0,0);
        var settings=Row(); themes.Width=Math.Max(154,TextRenderer.MeasureText(T("system"),Font).Width+38); themes.AccessibleName=T("theme");
        foreach(string id in new[]{"system","dark","light"}) themes.Items.Add(T(id));
        themes.SelectedIndex=0; settings.Controls.Add(themes);
        release=Btn("update",async delegate { await Updates(true); }); settings.Controls.Add(release); head.Controls.Add(settings,1,0); root.Controls.Add(head,0,0);
        var target=Stack(); target.RowCount=2; target.RowStyles.Add(new RowStyle(SizeType.Absolute,36)); target.RowStyles.Add(new RowStyle(SizeType.Percent,100));
        target.Controls.Add(Caption(T("client")+"   ·   "+T(Mainland?"editionCN":"editionINT")+"   ·   "+VersionLabel,11),0,0);
        var picker=new TableLayoutPanel {Dock=DockStyle.Fill,ColumnCount=4}; picker.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize)); picker.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,100));
        picker.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));picker.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
        scope.Items.AddRange(new object[]{T("scopeCN"),T("scopeAll")});scope.SelectedIndex=0; scope.Visible=Mainland; scope.Width=119; picker.Controls.Add(scope,0,0);
        clients.Dock=DockStyle.Top;clients.AccessibleName=T("client");picker.Controls.Add(clients,1,0);
        refresh=Btn("scan",async delegate {await Scan();});browse=Btn("choose",ChooseClient);
        picker.Controls.Add(refresh,2,0);picker.Controls.Add(browse,3,0);target.Controls.Add(picker,0,1);root.Controls.Add(target,0,1);
        var split=new TableLayoutPanel {Dock=DockStyle.Fill,ColumnCount=2};
        split.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,30));split.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,70));
        foreach(var list in new[]{groups,actions}) {list.BorderStyle=BorderStyle.None;list.Dock=DockStyle.Fill;list.IntegralHeight=false;list.DrawMode=DrawMode.OwnerDrawFixed;list.ItemHeight=32;list.DrawItem+=DrawRow;}
        groups.AccessibleName=T("title"); actions.AccessibleName=T("run");split.Controls.Add(groups,0,0);split.Controls.Add(actions,1,0);body.Dock=DockStyle.Fill;body.Controls.Add(split);root.Controls.Add(body,0,2);
        hint.Dock=DockStyle.Fill;hint.TextAlign=ContentAlignment.MiddleLeft;root.Controls.Add(hint,0,3);
        var foot=new TableLayoutPanel {Dock=DockStyle.Fill,ColumnCount=4};
        foreach(var kind in new[]{SizeType.Percent,SizeType.AutoSize,SizeType.AutoSize,SizeType.AutoSize})foot.ColumnStyles.Add(new ColumnStyle(kind,kind==SizeType.Percent?100:0));
        state.Dock=DockStyle.Fill;state.TextAlign=ContentAlignment.MiddleLeft;state.Cursor=Cursors.Hand;state.Click+=delegate{ShowDetails();};foot.Controls.Add(state,0,0);
        minutes.Minimum=1;minutes.Maximum=240;minutes.Value=5;minutes.Width=57;duration.Controls.Add(Caption(T("duration"),9));duration.Controls.Add(minutes);foot.Controls.Add(duration,1,0);
        details=Btn("details",ShowDetails);foot.Controls.Add(details,2,0);run=Btn("run",async delegate{await ExecuteSelected();});foot.Controls.Add(run,3,0);root.Controls.Add(foot,0,4);
        groups.SelectedIndexChanged+=delegate{Populate();};
        actions.SelectedIndexChanged+=delegate{Describe();};
        foreach(string key in new[]{"launch","cache","restore","measure"})groups.Items.Add(new Item{Key=key,Text=T(key)});
        foreach(var combo in new[]{scope,clients,themes}) {
            combo.DrawMode=DrawMode.OwnerDrawFixed;
            combo.DrawItem+=delegate(object sender,DrawItemEventArgs e){
                if(e.Index<0)return;
                var item=(ComboBox)sender; bool selected=(e.State & DrawItemState.Selected)!=0 && item.DroppedDown;
                using(var brush=new SolidBrush(selected?blue:field))e.Graphics.FillRectangle(brush,e.Bounds);
                TextRenderer.DrawText(e.Graphics,item.Items[e.Index].ToString(),Font,e.Bounds,selected?Color.White:ink,TextFormatFlags.Left|TextFormatFlags.VerticalCenter|TextFormatFlags.EndEllipsis|TextFormatFlags.NoPrefix);
            };
        }
        groups.SelectedIndex=0;scope.SelectedIndexChanged+=async delegate{clients.SelectedIndex=-1;Populate();await Scan();};
        themes.SelectedIndexChanged+=delegate{ApplyTheme();};
        clients.SelectedIndexChanged+=delegate{Describe();};state.Text=T("ready");ApplyTheme();
        SystemEvents.UserPreferenceChanged+=SystemThemeChanged;
        FormClosed+=delegate{SystemEvents.UserPreferenceChanged-=SystemThemeChanged;};
        FormClosing+=delegate(object o,FormClosingEventArgs e){if(busy){e.Cancel=true;DialogText(T("busy"),false);}};
        Shown+=async delegate{var updates=Updates(false);await Scan();await updates;};
    }
    void SystemThemeChanged(object sender,UserPreferenceChangedEventArgs e) {
        if(IsHandleCreated && !IsDisposed && themes.SelectedIndex==0) BeginInvoke((Action)ApplyTheme);
    }
    void DrawRow(object sender, DrawItemEventArgs e) {
        if(e.Index<0)return;var list=(ListBox)sender;bool selected=(e.State&DrawItemState.Selected)!=0;
        using(var brush=new SolidBrush(selected?blue:field))e.Graphics.FillRectangle(brush,e.Bounds);
        var r=e.Bounds;r.X+=9;r.Width-=12;
        TextRenderer.DrawText(e.Graphics,list.Items[e.Index].ToString(),Font,r,selected?Color.White:ink,TextFormatFlags.VerticalCenter|TextFormatFlags.EndEllipsis|TextFormatFlags.NoPrefix);
        e.DrawFocusRectangle();
    }
    void ApplyTheme() {
        bool dark=themes.SelectedIndex==1 || (themes.SelectedIndex==0 && Convert.ToInt32(Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize","AppsUseLightTheme",1))==0);
        paper=dark?Color.FromArgb(26,29,34):Color.FromArgb(246,247,249);
        field=dark?Color.FromArgb(39,43,49):Color.White;ink=dark?Color.WhiteSmoke:Color.FromArgb(30,40,52);
        PaintControls(this);run.BackColor=blue;run.ForeColor=Color.White;state.ForeColor=dark?Color.LightSkyBlue:blue;
        if(IsHandleCreated)Chrome(this);
    }
    protected override void OnHandleCreated(EventArgs e){base.OnHandleCreated(e);Chrome(this);}
    [System.Runtime.InteropServices.DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr hwnd,int attr,ref int val,int size);
    static void RoundWindow(Form f){
        var old=f.Region;
        if(f.WindowState==FormWindowState.Normal && f.Width>16 && f.Height>16){
            int w=f.Width,h=f.Height,d=14;
            using(var path=new System.Drawing.Drawing2D.GraphicsPath()){
                path.AddArc(0,0,d,d,180,90);path.AddArc(w-d,0,d,d,270,90);
                path.AddArc(w-d,h-d,d,d,0,90);path.AddArc(0,h-d,d,d,90,90);path.CloseFigure();f.Region=new Region(path);
            }
        }else{f.Region=null;}
        if(old!=null)old.Dispose();
    }
    void Chrome(Form f){int dark=paper.GetBrightness()<0.5?1:0,round=2;DwmSetWindowAttribute(f.Handle,20,ref dark,4);if(DwmSetWindowAttribute(f.Handle,33,ref round,4)!=0)RoundWindow(f);}
    void PaintControls(Control c){
        c.BackColor=(c is ListBox||c is Button||c is TextBox||c is ComboBox||c is NumericUpDown)?field:paper;c.ForeColor=ink;
        foreach(Control child in c.Controls)PaintControls(child);c.Invalidate();
    }
    void Populate(){
        actions.Items.Clear();var g=groups.SelectedItem as Item;if(g==null)return;
        string ids=g.Key=="launch"?"play cleanPlay tune optimize":g.Key=="cache"?"preview clean move status install heal uninstall":g.Key=="restore"?"restoreAll restorePower restoreCache setup removeSetup":"diagnostics monitor";
        if(g.Key=="launch" && Scope=="All")ids+=" foxo";
        foreach(var id in ids.Split(' '))actions.Items.Add(new Item{Key=id,Text=T(id)});actions.SelectedIndex=0;
    }
    bool NeedsClient(string id){return id=="play"||id=="cleanPlay"||id=="foxo";}
    void Describe(){
        string id=ActionId;
        hint.Text=NeedsClient(id)?T("jpHint"):id=="restoreCache"||id=="restoreAll"?T("restoreHint"):id=="monitor"||id=="diagnostics"?T("csvHint"):id=="clean"||id=="preview"||id=="move"?T("cacheHint"):"";
        if(Scope=="All" && " move status install heal uninstall optimize setup removeSetup monitor ".Contains(" "+id+" "))hint.Text=(T("cnTools")+" "+hint.Text).Trim();
        duration.Visible=id=="monitor"||id=="diagnostics";
        var c=clients.SelectedItem as Item;
        if(run!=null)run.Enabled=!busy && id!="" && (!NeedsClient(id)||(c!=null && c.Folder!=null && (id!="foxo"||c.Key=="JP")));
    }
    void LockUI(bool locked){
        busy=locked;foreach(Control c in new Control[]{groups,actions,clients,scope,browse,refresh,minutes})c.Enabled=!locked;Describe();
    }
}
