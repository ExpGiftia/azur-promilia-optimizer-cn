using System;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Windows.Forms;

internal partial class Optimizer {
    Form Popup(string title, Size size) {
        var f=new Form{Text=title,Font=Font,ClientSize=size,MinimumSize=new Size(420,260),
            ShowInTaskbar=false,StartPosition=FormStartPosition.CenterParent,MinimizeBox=false,MaximizeBox=false,AutoScaleMode=AutoScaleMode.Dpi};
        f.HandleCreated+=delegate{Chrome(f);};f.SizeChanged+=delegate{if(f.IsHandleCreated)Chrome(f);};return f;
    }
    void ShowDetails(){DialogText(String.IsNullOrWhiteSpace(log)?state.Text:log,false);}
    bool DialogText(string text,bool confirm) {
        using(var f=Popup(T(confirm?"confirm":"details"),new Size(620,365))){
            var panel=Stack();panel.Padding=new Padding(14);panel.RowCount=2;
            panel.RowStyles.Add(new RowStyle(SizeType.Percent,100));panel.RowStyles.Add(new RowStyle(SizeType.Absolute,47));
            var box=new TextBox{Text=text,ReadOnly=true,Multiline=true,ScrollBars=ScrollBars.Vertical,Dock=DockStyle.Fill,BorderStyle=BorderStyle.None};
            panel.Controls.Add(box,0,0);
            var foot=Row();foot.FlowDirection=FlowDirection.RightToLeft;
            var back=Btn(confirm?"cancel":"close",()=>f.DialogResult=DialogResult.Cancel);foot.Controls.Add(back);f.CancelButton=back;
            if(confirm)foot.Controls.Add(Btn("ok",()=>f.DialogResult=DialogResult.OK));
            else foot.Controls.Add(Btn("copy",()=>{try{Clipboard.SetText(box.SelectedText.Length>0?box.SelectedText:box.Text);}catch(System.Runtime.InteropServices.ExternalException){box.SelectAll();box.Focus();}}));
            panel.Controls.Add(foot,0,1);f.Controls.Add(panel);PaintControls(f);f.Shown+=delegate{box.Select(0,0);};
            return f.ShowDialog(this)==DialogResult.OK;
        }
    }
    void ChooseClient() {
        string[] servers=Scope=="CN"?new[]{"CN"}:Scope=="All"?new[]{"CN","JP","TW","KR"}:new[]{"JP","TW","KR"};
        var region=Combo();region.Items.AddRange(servers);region.SelectedIndex=0;
        var folder=PickFolder(true,region);
        if(folder==null)return;
        string server=(string)region.Tag;
        var item=new Item{Key=server,Folder=folder,Text=server+"   ·   "+folder,Manual=true};
        clients.Items.Add(item);clients.SelectedItem=item;
    }
    string PickFolder(bool game,ComboBox region) {
        string result=null;
        using(var f=Popup(T("choose"),new Size(650,460))){
            var grid=Stack();grid.Padding=new Padding(14);grid.RowCount=5;
            foreach(int h in new[]{48,37,40,-1,49})grid.RowStyles.Add(h<0?new RowStyle(SizeType.Percent,100):new RowStyle(SizeType.Absolute,h));
            var message=new Label{Text=T(game?"gameFolder":"cacheFolder"),AutoEllipsis=true,Dock=DockStyle.Fill};
            var path=new TextBox{Dock=DockStyle.Fill};var list=new ListBox{Dock=DockStyle.Fill};var nav=Row();var footer=Row();footer.FlowDirection=FlowDirection.RightToLeft;
            Action<string> show=delegate(string dir){
                try{
                    string[] entries;
                    if(String.IsNullOrWhiteSpace(dir)){dir="";entries=DriveInfo.GetDrives().Where(d=>d.DriveType==DriveType.Fixed && d.IsReady).Select(d=>d.RootDirectory.FullName).ToArray();}
                    else{dir=Path.GetFullPath(dir);entries=Directory.GetDirectories(dir).OrderBy(p=>p,StringComparer.CurrentCultureIgnoreCase).ToArray();}
                    list.Items.Clear();list.Items.AddRange(entries);path.Text=dir;message.Text=T(game?"gameFolder":"cacheFolder");
                }catch(Exception e){message.Text=e.Message;}
            };
            nav.Controls.Add(Btn("drives",()=>show("")));nav.Controls.Add(Btn("up",()=>{try{var p=Directory.GetParent(path.Text);show(p==null?"":p.FullName);}catch{show("");}}));
            if(region!=null){nav.Controls.Add(Caption(T("server"),9));nav.Controls.Add(region);}
            path.KeyDown+=delegate(object o,KeyEventArgs e){if(e.KeyCode==Keys.Enter){e.SuppressKeyPress=true;show(path.Text);}};
            list.DoubleClick+=delegate{if(list.SelectedItem!=null)show(list.SelectedItem.ToString());};
            footer.Controls.Add(Btn("ok",()=>{
                try{
                    string dir=Convert.ToString(list.SelectedItem??path.Text).Trim();
                    if(!Directory.Exists(dir)||!System.Text.RegularExpressions.Regex.IsMatch(dir,@"^[a-zA-Z]:\\"))throw new IOException(T(game?"gameFolder":"cacheFolder"));
                    dir=Path.GetFullPath(dir);
                    if(game){
                        string key=region.SelectedItem.ToString();string[] names=key=="JP"?new[]{"AzurPromiliaJP"}:key=="CN"?new[]{"AzurPromilia"}:new[]{"AzurPromilia"+key,"AzurPromilia"};
                        if(!names.Any(n=>File.Exists(Path.Combine(dir,n+".exe"))&&Directory.Exists(Path.Combine(dir,n+"_Data"))))throw new IOException(T("gameFolder"));
                        region.Tag=key;
                    }
                    result=dir;f.DialogResult=DialogResult.OK;
                }catch(Exception e){message.Text=e.Message;}
            }));
            var back=Btn("cancel",()=>f.DialogResult=DialogResult.Cancel);f.CancelButton=back;footer.Controls.Add(back);
            path.TextChanged+=delegate{list.ClearSelected();};
            grid.Controls.Add(message,0,0);grid.Controls.Add(path,0,1);grid.Controls.Add(nav,0,2);grid.Controls.Add(list,0,3);grid.Controls.Add(footer,0,4);
            f.Controls.Add(grid);PaintControls(f);show("");f.ShowDialog(this);
        }
        return result;
    }
}
