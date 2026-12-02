using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Pipes;
using System.Linq;
using System.Net;
using System.Security.AccessControl;
using System.Security.Principal;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;

internal partial class Optimizer {
    static string Quote(string value) {
        if(value.IndexOf('"')>=0 || value.Any(char.IsControl))throw new ArgumentException("Invalid argument.");
        return "\""+value+new string('\\',value.Length-value.TrimEnd('\\').Length)+"\"";
    }
    static readonly string home=AppDomain.CurrentDomain.BaseDirectory;
    async Task<int> Worker(string id, Item client, string folder, bool elevated, Action<string> output) {
        string scopeKey=Scope; int seconds=(int)minutes.Value*60;
        var progress=new Progress<string>(line=>output(line));
        return await Task.Run(delegate{
            string pipeName="optimizer-"+Guid.NewGuid().ToString("N");
            var access=new PipeSecurity();
            access.SetAccessRuleProtection(true,false);
            access.AddAccessRule(new PipeAccessRule(WindowsIdentity.GetCurrent().User,PipeAccessRights.FullControl,AccessControlType.Allow));
            access.AddAccessRule(new PipeAccessRule(new SecurityIdentifier(WellKnownSidType.BuiltinAdministratorsSid,null),PipeAccessRights.Write,AccessControlType.Allow));
            using(var pipe=new NamedPipeServerStream(pipeName,PipeDirection.In,1,PipeTransmissionMode.Byte,PipeOptions.Asynchronous,4096,4096,access)){
                var connected=pipe.BeginWaitForConnection(null,null);
                var args=new List<string>{"-NoLogo","-NoProfile","-NonInteractive","-ExecutionPolicy","Bypass","-File",Quote(Path.Combine(home,@"gui\Invoke-GuiTask.ps1")),"-Action",id,"-Scope",scopeKey,"-Language",Language,"-Pipe",pipeName,"-Seconds",seconds.ToString()};
                if(client!=null && client.Folder!=null){args.AddRange(new[]{"-Server",client.Key});if(client.Manual)args.Add("-Manual");}
                if(!String.IsNullOrEmpty(folder))args.AddRange(new[]{"-Folder",Quote(folder)});
                var info=new ProcessStartInfo(Path.Combine(Environment.SystemDirectory,@"WindowsPowerShell\v1.0\powershell.exe"),String.Join(" ",args));
                info.WorkingDirectory=home;info.UseShellExecute=elevated;info.WindowStyle=ProcessWindowStyle.Hidden;info.CreateNoWindow=true;if(elevated)info.Verb="runas";
                using(var process=Process.Start(info)){
                    while(!connected.AsyncWaitHandle.WaitOne(100)){
                        if(process.HasExited && !connected.IsCompleted)throw new IOException("PowerShell exited before connecting ("+process.ExitCode+").");
                    }
                    pipe.EndWaitForConnection(connected);
                    using(var reader=new StreamReader(pipe,Encoding.UTF8)){
                        string line;while((line=reader.ReadLine())!=null)((IProgress<string>)progress).Report(line);
                    }
                    process.WaitForExit();return process.ExitCode;
                }
            }
        });
    }
    async Task Scan(){
        if(busy)return;LockUI(true);state.Text=T("running")+" · "+T("scan");log="";
        var old=clients.SelectedItem as Item;
        clients.Items.Clear();clients.Items.Add(new Item{Text=T("none")});clients.SelectedIndex=0;
        try{
            int code=await Worker("scan",null,null,false,line=>{
                var cols=line.Split('|');if(cols.Length==3 && cols[0]=="CLIENT"){
                    string dir=Encoding.UTF8.GetString(Convert.FromBase64String(cols[2]));
                    var item=new Item{Key=cols[1],Folder=dir,Text=cols[1]+"   ·   "+dir};clients.Items.Add(item);log+=item.Text+Environment.NewLine;
                }else if(line.Length>0)log+=line+Environment.NewLine;
            });
            if(code!=0)throw new IOException("PowerShell ("+code+")");
            if(old!=null && old.Folder!=null){for(int i=1;i<clients.Items.Count;i++){var item=(Item)clients.Items[i];if(item.Key==old.Key && item.Folder==old.Folder)clients.SelectedIndex=i;}}
            if(clients.Items.Count==2)clients.SelectedIndex=1;
            state.Text=T("client")+" · "+(clients.Items.Count-1);
        }catch(Exception e){log+=e.Message;state.Text=T("failed");}finally{LockUI(false);}
    }
    async Task ExecuteSelected() {
        if(busy || !run.Enabled)return;
        string id=ActionId;var client=NeedsClient(id)?clients.SelectedItem as Item:null;
        string folder=client==null?null:client.Folder;
        if(id=="move"||id=="install"||id=="heal"){
            folder=PickFolder(false,null);if(folder==null)return;
        }
        bool change=!new[]{"preview","status","diagnostics","monitor"}.Contains(id);
        if(change && !DialogText(T("confirm")+"\r\n\r\n"+T(id)+(folder==null?"":"\r\n"+folder)+"\r\n\r\n"+hint.Text,true))return;
        bool elevated=new[]{"play","cleanPlay","foxo","optimize","setup","removeSetup","restoreAll","restoreCache"}.Contains(id);
        // A named semaphore also serializes different language packages on the same desktop.
        using(var gate=new Semaphore(1,1,@"Local\ExpGiftia.Optimizer.Gui.Operation")){
            if(!gate.WaitOne(0)){DialogText(T("busy"),false);return;}
            try{
                log="";LockUI(true);state.Text=T("running")+" · "+T(id);
                int code=await Worker(id,client,folder,elevated,line=>{log+=line+Environment.NewLine;});
                state.Text=T(code==0?"done":"failed");if(code!=0)ShowDetails();
            }catch(Exception e){log+=e.Message;state.Text=T("failed");ShowDetails();}
            finally{LockUI(false);gate.Release();}
        }
    }
    const string Repo="https://github.com/ExpGiftia/azur-promilia-optimizer";
    sealed class UpdateClient:WebClient{
        protected override WebRequest GetWebRequest(Uri uri){var req=base.GetWebRequest(uri);req.Timeout=8000;return req;}
    }
    async Task Updates(bool manual){
        if(checking)return;checking=true;release.Enabled=false;
        string project=Repo+(Mainland?"-cn":"");
        try {
            string tag=await Task.Run(delegate{
                using(var wc=new UpdateClient()){
                    wc.Headers["User-Agent"]="Azur-Promilia-Optimizer-GUI";wc.Encoding=Encoding.UTF8;
                    string json=wc.DownloadString(project.Replace("https://github.com/","https://api.github.com/repos/")+"/releases/latest");
                    return Convert.ToString(new JavaScriptSerializer().Deserialize<Dictionary<string,object>>(json)["tag_name"]);
                }
            });
            if(IsDisposed||Disposing)return;
            if(!Regex.IsMatch(tag??"",@"^v\d+\.\d+\.\d+$"))throw new InvalidDataException(tag);
            // The final release of the same numeric version is newer than this beta.
            if(new Version(tag.Substring(1))>=new Version(AssemblyVersionNumber())){
                if(DialogText(T("new")+"\r\n"+tag,true))Process.Start(new ProcessStartInfo(project+"/releases/tag/"+tag){UseShellExecute=true});
            }else if(manual)DialogText(T("current")+" · "+tag+"\r\n\r\n"+VersionLabel,false);
        }catch(Exception e){if(manual && !IsDisposed)DialogText(T("failed")+"\r\n"+e.Message,false);}
        finally{checking=false;if(!IsDisposed)release.Enabled=true;}
    }
    static string AssemblyVersionNumber(){return VersionLabel.Substring(1).Split('-')[0];}
}
