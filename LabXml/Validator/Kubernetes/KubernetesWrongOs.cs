using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Xml;

namespace AutomatedLab
{
    /// <summary>
    /// This validator checks for an even or uneven Kubernetes Control Plane node count.
    /// </summary>
    public class KubernetesWrongOs : LabValidator, IValidate
    {
        public KubernetesWrongOs()
        {
            messageContainer = RunValidation();
        }

        public override IEnumerable<ValidationMessage> Validate()
        {
            var machines = lab.Machines.Where(m => m.Roles.Count(r => r.Name == Roles.Kubernetes) > 0);
            foreach (var machine in machines)
            {
                yield return new ValidationMessage()
                {
                    Message = machine.OperatingSystemType != OperatingSystemType.Linux ? $"Error: AutomatedLab only supports Kubernetes on Linux, but {machine.Name} uses {machine.OperatingSystem}" : $"Success: {machine.Name} uses {machine.OperatingSystem}",
                    TargetObject = machine.ToString(),
                    ValueName = machine.OperatingSystem,
                    Type = machine.OperatingSystemType != OperatingSystemType.Linux ? MessageType.Error : MessageType.Information
                };
            }
        }

    }
}
