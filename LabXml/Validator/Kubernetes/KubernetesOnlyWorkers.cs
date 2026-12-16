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
    public class KubernetesOnlyWorkers : LabValidator, IValidate
    {
        public KubernetesOnlyWorkers()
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
                    Message = controlPlanes.Count() == 0 ? $"Error: No Control Plane nodes in {cluster.Key}" : $"Enough Control Plane Nodes in {cluster.Key}",
                    TargetObject = cluster.Key,
                    ValueName = cluster.Key,
                    Type = controlPlanes.Count() == 0 ? MessageType.Error : MessageType.Information
                };
            }
        }

    }
}
