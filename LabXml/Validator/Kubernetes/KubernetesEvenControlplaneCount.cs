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
    public class KubernetesEvenControlplaneCount : LabValidator, IValidate
    {
        public KubernetesEvenControlplaneCount()
        {
            messageContainer = RunValidation();
        }

        public override IEnumerable<ValidationMessage> Validate()
        {
            var clusters = lab.Machines.Where(m => m.Roles.Count(r => r.Name == Roles.Kubernetes) > 0).GroupBy(m => m.Roles.FirstOrDefault(r => r.Name == Roles.Kubernetes).Properties["ClusterName"]);
            foreach (var cluster in clusters)
            {
                var controlPlanes = cluster.Where(m => m.Roles.Count(r => r.Name == Roles.Kubernetes && r.Properties["NodeRole"] == "ControlPlane") > 0);
                yield return new ValidationMessage()
                {
                    Message = controlPlanes.Count() % 2 == 0 ? $"Error: Uneven number of Control Plane nodes in {cluster.Key}" : $"Even number of Control Plane nodes in {cluster.Key}",
                    TargetObject = controlPlanes.ToString(),
                    ValueName = cluster.Key,
                    Type = controlPlanes.Count() % 2 == 0 ? MessageType.Error : MessageType.Information
                };
            }
        }

    }
}
